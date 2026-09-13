import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/** WebDAV 同步配置 */
export interface WebDavConfig {
  server: string;
  username: string;
  password: string;
  /** 云端目录（仓库根），默认 Notebook，可浏览选择 Notebook 下子目录 */
  remoteDir: string;
}

const PREF_NAME = 'easymark_settings';
const KEY_SERVER = 'webdav_server';
const KEY_USER = 'webdav_username';
const KEY_PASS = 'webdav_password';
const KEY_REMOTE_DIR = 'webdav_remote_dir';
const DEFAULT_REMOTE_DIR = 'Notebook';

/** 设置持久化（@ohos.data.preferences） */
export class Prefs {
  static async load(context: common.UIAbilityContext): Promise<WebDavConfig> {
    const prefs = await preferences.getPreferences(context, PREF_NAME);
    const server = await prefs.get(KEY_SERVER, '');
    const username = await prefs.get(KEY_USER, '');
    const password = await prefs.get(KEY_PASS, '');
    const remoteDir = await prefs.get(KEY_REMOTE_DIR, DEFAULT_REMOTE_DIR);
    return {
      server: server as string,
      username: username as string,
      password: password as string,
      remoteDir: remoteDir as string
    };
  }

  static async save(context: common.UIAbilityContext, cfg: WebDavConfig): Promise<void> {
    const prefs = await preferences.getPreferences(context, PREF_NAME);
    await prefs.put(KEY_SERVER, cfg.server);
    await prefs.put(KEY_USER, cfg.username);
    await prefs.put(KEY_PASS, cfg.password);
    await prefs.put(KEY_REMOTE_DIR, cfg.remoteDir);
    await prefs.flush();
  }
}
