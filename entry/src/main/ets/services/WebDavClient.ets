import { util } from '@kit.ArkTS';
import { webdavRequest } from './PropfindSocket';

/** 远端文件条目（PROPFIND 解析结果） */
export interface RemoteFile {
  name: string;
  lastModified: number;
  isDir: boolean;
}

/**
 * WebDAV 客户端。
 * 协议对齐原版易码（sardine 同语义）：
 * 全部操作（PROPFIND/GET/PUT/DELETE/OPTIONS）走原生 socket 手写 HTTP
 * （鸿蒙 http 封装层对非标准 method/自定义请求报 Parameter error，真机已证）。
 * https 首次超时后自动降级 http 明文（socketServer 缓存，后续直连明文）。
 */
export class WebDavClient {
  server: string = '';
  /** 实际请求地址：TLS socket 在鸿蒙收不到响应，自动降级 http 明文 */
  socketServer: string = '';
  username: string = '';
  password: string = '';

  constructor(server: string, username: string, password: string) {
    this.server = server.endsWith('/') ? server.substring(0, server.length - 1) : server;
    // TLS socket 在鸿蒙真机上 send 后收不到服务器响应（已证），
    // WebDAV 请求直接走 http 明文，避免每次先等 15s TLS 超时。
    this.socketServer = this.server.startsWith('https://')
      ? this.server.replace('https://', 'http://')
      : this.server;
    this.username = username;
    this.password = password;
  }

  private authHeader(): string {
    const encoder = new util.TextEncoder();
    const bytes = encoder.encodeInto(`${this.username}:${this.password}`);
    const helper = new util.Base64Helper();
    return `Basic ${helper.encodeToStringSync(bytes)}`;
  }

  /** 测试连接：OPTIONS 探测 */
  async testConnection(): Promise<string> {
    const r0 = await webdavRequest('OPTIONS', this.socketServer,
      this.username, this.password, '/', '', '');
    return `HTTP ${r0[0]}`;
  }

  /** PROPFIND 列目录（深度 1），返回文件/目录列表 */
  async propfind(remotePath: string): Promise<RemoteFile[]> {
    const xml = '<?xml version="1.0" encoding="utf-8"?>' +
      '<d:propfind xmlns:d="DAV:">' +
      '<d:prop><d:getlastmodified/><d:getcontentlength/><d:resourcetype/></d:prop>' +
      '</d:propfind>';
    const r1 = await webdavRequest('PROPFIND', this.socketServer,
      this.username, this.password, remotePath, xml, 'Depth: 1');
    // TLS socket 在鸿蒙上 send 后收不到响应（已证）；能返回说明走了 http 降级，
    // 统一切明文，后续 GET/PUT 直连，避免每次等待 TLS 超时。
    if (this.socketServer.startsWith('https://')) {
      this.socketServer = this.socketServer.replace('https://', 'http://');
    }
    return parseMultistatus(r1[1]);
  }

  /** GET 下载文本 */
  async downloadNote(remotePath: string): Promise<string> {
    const r2 = await webdavRequest('GET', this.socketServer,
      this.username, this.password, remotePath, '', '');
    if (r2[0] === 200) {
      return r2[1];
    }
    throw new Error(`GET ${remotePath} -> ${r2[0]}`);
  }

  /** PUT 上传文本（覆盖式） */
  async uploadNote(remotePath: string, content: string): Promise<void> {
    const r3 = await webdavRequest('PUT', this.socketServer,
      this.username, this.password, remotePath, content, 'Content-Type: text/markdown; charset=utf-8');
    if (r3[0] >= 300) {
      throw new Error(`PUT ${remotePath} -> ${r3[0]}`);
    }
  }

  /** DELETE 删除远程文件 */
  async deleteRemote(remotePath: string): Promise<void> {
    const r4 = await webdavRequest('DELETE', this.socketServer,
      this.username, this.password, remotePath, '', '');
    if (r4[0] >= 300 && r4[0] !== 404) {
      throw new Error(`DELETE ${remotePath} -> ${r4[0]}`);
    }
  }

  /** MKCOL 建目录 */
  async makeCollection(remotePath: string): Promise<void> {
    const r5 = await webdavRequest('MKCOL', this.socketServer,
      this.username, this.password, remotePath, '', '');
    if (r5[0] >= 300 && r5[0] !== 405) {
      throw new Error(`MKCOL ${remotePath} -> ${r5[0]}`);
    }
  }

  /** MOVE 远程改名 */
  async move(remotePath: string, destPath: string): Promise<void> {
    const r6 = await webdavRequest('MOVE', this.socketServer,
      this.username, this.password, remotePath, '',
      `Destination: ${this.socketServer}${destPath}`);
    if (r6[0] >= 300) {
      throw new Error(`MOVE ${remotePath} -> ${r6[0]}`);
    }
  }
}

/**
 * 解析 WebDAV multistatus XML。
 * 宽松匹配命名空间前缀（d:/D:/空），提取：href（文件名）+ getlastmodified（修改时间）+ resourcetype（是否目录）。
 */
export function parseMultistatus(xml: string): RemoteFile[] {
  const files: RemoteFile[] = [];
  const respRe = /<(?:[a-zA-Z0-9_-]*:)?response[^>]*>([\s\S]*?)<\/(?:[a-zA-Z0-9_-]*:)?response>/g;
  const hrefRe = /<(?:[a-zA-Z0-9_-]*:)?href[^>]*>([^<]*)<\/(?:[a-zA-Z0-9_-]*:)?href>/;
  const lmRe = /<(?:[a-zA-Z0-9_-]*:)?getlastmodified[^>]*>([^<]*)<\/(?:[a-zA-Z0-9_-]*:)?getlastmodified>/;
  const rtRe = /<(?:[a-zA-Z0-9_-]*:)?resourcetype[^>]*>([\s\S]*?)<\/(?:[a-zA-Z0-9_-]*:)?resourcetype>/;
  let m: RegExpExecArray | null = respRe.exec(xml);
  while (m !== null) {
    const block = m[1];
    const h = hrefRe.exec(block);
    if (h !== null) {
      let href = h[1];
      try {
        href = decodeURIComponent(href);
      } catch (e) {
        // 保持原样
      }
      const name = href.substring(href.lastIndexOf('/') + 1);
      if (name.length > 0 && name !== '.') {
        const rt = rtRe.exec(block);
        const isDir = rt !== null && rt[1].indexOf('collection') >= 0;
        let lastModified = 0;
        const lm = lmRe.exec(block);
        if (lm !== null) {
          const ts = Date.parse(lm[1]);
          if (!Number.isNaN(ts)) {
            lastModified = ts;
          }
        }
        files.push({ name: name, lastModified: lastModified, isDir: isDir });
      }
    }
    m = respRe.exec(xml);
  }
  return files;
}
