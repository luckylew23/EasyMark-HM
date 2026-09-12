import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

/**
 * WebDAV 客户端（阶段 0 骨架）。
 *
 * 已实现：OPTIONS 探测 / GET 下载 / PUT 上传 / DELETE 删除。
 * 待阶段 2 实现：
 *  - PROPFIND 列目录（注意：http.RequestMethod 枚举不含 PROPFIND，
 *    候选方案：①运行时验证字符串 method ②@ohos/axios 自定义 method
 *    ③X-HTTP-Method-Override ④原生 socket 手写请求。真机验证后定案）
 *  - MKCOL 建目录 / MOVE 重命名
 *  - XML multistatus 解析
 */
export class WebDavClient {
  server: string = '';
  username: string = '';
  password: string = '';

  constructor(server: string, username: string, password: string) {
    this.server = server.endsWith('/') ? server.substring(0, server.length - 1) : server;
    this.username = username;
    this.password = password;
  }

  private authHeader(): string {
    const encoder = new util.TextEncoder();
    const bytes = encoder.encodeInto(`${this.username}:${this.password}`);
    const helper = new util.Base64Helper();
    return `Basic ${helper.encodeToStringSync(bytes)}`;
  }

  /** 测试连接：OPTIONS 探测服务器可达性与认证 */
  async testConnection(): Promise<string> {
    const req = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.OPTIONS,
      header: {
        'Authorization': this.authHeader()
      },
      connectTimeout: 10000,
      readTimeout: 15000
    };
    const resp = await req.request(`${this.server}/`, options);
    req.destroy();
    return `HTTP ${resp.responseCode}`;
  }

  /** 下载笔记内容（GET） */
  async downloadNote(remotePath: string): Promise<string> {
    const req = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: {
        'Authorization': this.authHeader()
      },
      expectDataType: http.HttpDataType.STRING,
      readTimeout: 30000
    };
    const resp = await req.request(this.server + remotePath, options);
    req.destroy();
    if (resp.responseCode === 200) {
      return resp.result as string;
    }
    throw new Error(`GET ${remotePath} -> ${resp.responseCode}`);
  }

  /** 上传笔记内容（PUT，覆盖式） */
  async uploadNote(remotePath: string, content: string): Promise<void> {
    const req = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.PUT,
      header: {
        'Authorization': this.authHeader(),
        'Content-Type': 'text/markdown; charset=utf-8'
      },
      extraData: content,
      readTimeout: 30000
    };
    const resp = await req.request(this.server + remotePath, options);
    req.destroy();
    if (resp.responseCode >= 300) {
      throw new Error(`PUT ${remotePath} -> ${resp.responseCode}`);
    }
  }

  /** 删除远程文件（DELETE） */
  async deleteRemote(remotePath: string): Promise<void> {
    const req = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.DELETE,
      header: {
        'Authorization': this.authHeader()
      }
    };
    const resp = await req.request(this.server + remotePath, options);
    req.destroy();
    if (resp.responseCode >= 300) {
      throw new Error(`DELETE ${remotePath} -> ${resp.responseCode}`);
    }
  }

  /** 列出目录内容（PROPFIND，阶段 2 实现） */
  async listNotes(remoteDir: string): Promise<string[]> {
    // TODO(阶段2): PROPFIND + multistatus XML 解析
    throw new Error('PROPFIND not yet implemented (阶段2)');
  }
}
