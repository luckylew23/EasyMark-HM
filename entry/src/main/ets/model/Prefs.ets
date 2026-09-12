import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/** WebDAV 同步配置 */
export interface WebDavConfig {
  server: string;
  username: string;
  password: string;
}

const PREF_NAME = 'easymark_settings';
const KEY_SERVER = 'webdav_server';
const KEY_USER = 'webdav_username';
const KEY_PASS = 'webdav_password';

/** 设置持久化（@ohos.data.preferences） */
export class Prefs {
  static async load(context: common.UIAbilityContext): Promise<WebDavConfig> {
    const prefs = await preferences.getPreferences(context, PREF_NAME);
    const server = await prefs.get(KEY_SERVER, '');
    const username = await prefs.get(KEY_USER, '');
    const password = await prefs.get(KEY_PASS, '');
    return {
      server: server as string,
      username: username as string,
      password: password as string
    };
  }

  static async save(context: common.UIAbilityContext, cfg: WebDavConfig): Promise<void> {
    const prefs = await preferences.getPreferences(context, PREF_NAME);
    await prefs.put(KEY_SERVER, cfg.server);
    await prefs.put(KEY_USER, cfg.username);
    await prefs.put(KEY_PASS, cfg.password);
    await prefs.flush();
  }
}
