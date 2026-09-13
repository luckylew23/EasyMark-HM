import { socket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_TAG = 'EasyMarkSync';
const LOG_DOMAIN = 0xE001;

/**
 * 原生 socket 版 WebDAV 请求。
 *
 * 背景：鸿蒙 http 封装层（http.RequestMethod 枚举断言、@ohos/axios 透传、
 * http.request 的 GET/PUT）在真机上对非标准方法/自定义请求均报 Parameter error。
 * 唯一稳定通道：原生 socket 手写 HTTP 请求。
 *
 * 实测结论：
 * - https + TLSSocket：TLS 握手成功但 send 后收不到服务器响应（超时），未解
 * - http + TCPSocket：坚果云明文 http 可达（服务器正常响应），走此路
 * 首次 https 超时后自动降级 http；WebDavClient 缓存降级结果，后续直连明文。
 */

/** URL 解析结果 */
interface UrlParts {
  host: string;
  port: number;
  path: string;
  secure: boolean;
}

function parseUrl(url: string): UrlParts {
  let u = url;
  let secure = false;
  if (u.startsWith('https://')) {
    u = u.substring(8);
    secure = true;
  } else if (u.startsWith('http://')) {
    u = u.substring(7);
  }
  let path = '/';
  let host = u;
  const slash = u.indexOf('/');
  if (slash >= 0) {
    host = u.substring(0, slash);
    path = u.substring(slash);
  }
  let port = secure ? 443 : 80;
  const colon = host.lastIndexOf(':');
  if (colon > 0) {
    const p = Number(host.substring(colon + 1));
    if (!Number.isNaN(p)) {
      port = p;
    }
    host = host.substring(0, colon);
  }
  return { host: host, port: port, path: path, secure: secure };
}

function appendBytes(base: ArrayBuffer, extra: ArrayBuffer): ArrayBuffer {
  if (base.byteLength === 0) {
    return extra;
  }
  const merged = new ArrayBuffer(base.byteLength + extra.byteLength);
  const m = new Uint8Array(merged);
  m.set(new Uint8Array(base), 0);
  m.set(new Uint8Array(extra), base.byteLength);
  return merged;
}

/**
 * 解析 HTTP 响应。返回 [状态码, 响应体]。
 */
function parseHttpResponse(raw: string): [number, string] {
  const sep = raw.indexOf('\r\n\r\n');
  if (sep < 0) {
    return [0, raw];
  }
  const head = raw.substring(0, sep);
  let body = raw.substring(sep + 4);
  const statusLine = head.split('\r\n')[0];
  const status = Number(statusLine.split(' ')[1]);
  if (head.toLowerCase().indexOf('transfer-encoding: chunked') >= 0) {
    let decoded = '';
    let rest = body;
    for (;;) {
      const lineEnd = rest.indexOf('\r\n');
      if (lineEnd < 0) {
        break;
      }
      const sizeStr = rest.substring(0, lineEnd).trim();
      const size = parseInt(sizeStr, 16);
      if (Number.isNaN(size) || size <= 0) {
        break;
      }
      const chunk = rest.substring(lineEnd + 2, lineEnd + 2 + size);
      decoded = decoded + chunk;
      rest = rest.substring(lineEnd + 2 + size + 2);
    }
    body = decoded;
  } else {
    const cl = /content-length:\s*(\d+)/i.exec(head);
    if (cl !== null) {
      const len = Number(cl[1]);
      if (body.length > len) {
        body = body.substring(0, len);
      }
    }
  }
  return [status, body];
}

function buildRequest(method: string, server: string, username: string, password: string,
  path: string, body: string, extraHeaders: string): string {
  const url = parseUrl(server);
  const encoder = new util.TextEncoder();
  const auth = encoder.encodeInto(`${username}:${password}`);
  const b64 = new util.Base64Helper();
  // 路径逐段 URL 编码（支持中文文件名），保留 /
  const encodedPath = path.split('/').map((seg: string) => encodeURIComponent(seg)).join('/');
  const reqPath = url.path.endsWith('/') && encodedPath.startsWith('/')
    ? url.path.substring(0, url.path.length - 1) + encodedPath
    : url.path + encodedPath;
  const hostHeader = (url.port === 443 || url.port === 80) ? url.host : `${url.host}:${url.port}`;
  let req = `${method} ${reqPath} HTTP/1.1\r\n` +
    `Host: ${hostHeader}\r\n` +
    `Authorization: Basic ${b64.encodeToStringSync(auth)}\r\n`;
  if (extraHeaders.length > 0) {
    req = req + extraHeaders + '\r\n';
  }
  if (body.length > 0) {
    req = req + `Content-Length: ${body.length}\r\n`;
  }
  req = req + `Connection: close\r\n\r\n` + body;
  return req;
}

/**
 * 发送 WebDAV 请求（GET/PUT/DELETE/OPTIONS/PROPFIND/MKCOL/MOVE），返回 [状态码, 响应体]。
 * @param server 服务器根地址，如 https://dav.jianguoyun.com/dav
 * @param path 远程路径（相对 server 根），如 / 或 /Notebook/xx.md
 * @param body 请求体（PUT/PROPFIND），GET/DELETE 传 ''
 * @param extraHeaders 额外请求头（含 \r\n 结尾），如 'Depth: 1\r\n'
 */
export async function webdavRequest(method: string, server: string, username: string,
  password: string, path: string, body: string, extraHeaders: string): Promise<[number, string]> {
  try {
    return await requestInner(method, server, username, password, path, body, extraHeaders);
  } catch (e) {
    if (server.startsWith('https://')) {
      hilog.warn(LOG_DOMAIN, LOG_TAG,
        `${method} https failed (${(e as Error).message}), fallback to http`);
      return await requestInner(method, server.replace('https://', 'http://'),
        username, password, path, body, extraHeaders);
    }
    throw new Error((e as Error).message);
  }
}

async function requestInner(method: string, server: string, username: string,
  password: string, path: string, body: string, extraHeaders: string): Promise<[number, string]> {
  const url = parseUrl(server);
  const request = buildRequest(method, server, username, password, path, body, extraHeaders);
  hilog.info(LOG_DOMAIN, LOG_TAG,
    `${method} start ${url.host}:${url.port} secure=${url.secure} path=${path}`);

  return new Promise<[number, string]>((resolve, reject) => {
    let received = new ArrayBuffer(0);
    let settled = false;
    let timer: number = -1;
    let sock: socket.TLSSocket | socket.TCPSocket | null = null;

    const finish = (ok: boolean, val: string, status: number): void => {
      if (settled) {
        return;
      }
      settled = true;
      if (timer >= 0) {
        clearTimeout(timer);
      }
      try {
        if (sock !== null) {
          sock.close();
        }
      } catch (e) {
        // 忽略关闭错误
      }
      if (ok) {
        resolve([status, val]);
      } else {
        reject(new Error(val));
      }
    };

    const onMessage = (info: socket.SocketMessageInfo): void => {
      const arr = info.message as ArrayBuffer;
      hilog.info(LOG_DOMAIN, LOG_TAG, `${method} recv ${arr.byteLength}B`);
      received = appendBytes(received, arr);
      const decoder = new util.TextDecoder();
      const raw = decoder.decodeToString(new Uint8Array(received));
      if (raw.indexOf('\r\n\r\n') >= 0) {
        const parsed = parseHttpResponse(raw);
        const cl = /content-length:\s*(\d+)/i.exec(raw);
        if (parsed[0] !== 0 &&
          ((cl !== null && parsed[1].length >= Number(cl[1])) ||
            raw.toLowerCase().indexOf('transfer-encoding: chunked') >= 0 ||
            raw.toLowerCase().indexOf('connection: close') >= 0)) {
          finish(true, parsed[1], parsed[0]);
        }
      }
    };

    const onClose = (): void => {
      hilog.info(LOG_DOMAIN, LOG_TAG, `${method} close received=${received.byteLength}B`);
      if (!settled) {
        if (received.byteLength > 0) {
          const decoder = new util.TextDecoder();
          const raw = decoder.decodeToString(new Uint8Array(received));
          const parsed = parseHttpResponse(raw);
          if (parsed[0] !== 0) {
            finish(true, parsed[1], parsed[0]);
          } else {
            finish(false, `${method} 响应不完整（连接提前关闭）`, 0);
          }
        } else {
          finish(false, `${method} 连接被关闭（无响应）`, 0);
        }
      }
    };

    const onError = (e: Error): void => {
      hilog.error(LOG_DOMAIN, LOG_TAG, `${method} error: ${e.message}`);
      finish(false, `网络错误：${e.message}`, 0);
    };

    const doSendTls = (s: socket.TLSSocket): void => {
      s.send(request).then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, `${method} TLS sent`);
      }).catch((e: Error) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, `${method} send failed: ${e.message}`);
        finish(false, `发送失败：${e.message}`, 0);
      });
    };

    const doSendTcp = (s: socket.TCPSocket): void => {
      s.send({ data: request, encoding: 'utf-8' }).then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, `${method} TCP sent`);
      }).catch((e: Error) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, `${method} send failed: ${e.message}`);
        finish(false, `发送失败：${e.message}`, 0);
      });
    };

    timer = setTimeout(() => {
      hilog.error(LOG_DOMAIN, LOG_TAG, `${method} timeout`);
      finish(false, `${method} 超时`, 0);
    }, 15000);

    if (url.secure) {
      const tls = socket.constructTLSSocketInstance();
      sock = tls;
      tls.on('message', onMessage);
      tls.on('close', onClose);
      tls.on('error', onError);
      tls.bind({ address: '0.0.0.0', port: 0 }).then(() => {
        return tls.connect({
          address: { address: url.host, port: url.port },
          secureOptions: { key: '', cert: '' }
        });
      }).then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, `${method} TLS connected`);
        doSendTls(tls);
      }).catch((e: Error) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, `${method} TLS connect failed: ${e.message}`);
        finish(false, `TLS 连接失败：${e.message}`, 0);
      });
    } else {
      const tcp = socket.constructTCPSocketInstance();
      sock = tcp;
      tcp.on('message', onMessage);
      tcp.on('close', onClose);
      tcp.on('error', onError);
      tcp.bind({ address: '0.0.0.0', port: 0 }).then(() => {
        return tcp.connect({
          address: { address: url.host, port: url.port },
          timeout: 10000
        });
      }).then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, `${method} TCP connected`);
        doSendTcp(tcp);
      }).catch((e: Error) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, `${method} TCP connect failed: ${e.message}`);
        finish(false, `TCP 连接失败：${e.message}`, 0);
      });
    }
  });
}
