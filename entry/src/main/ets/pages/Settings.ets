import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Prefs } from '../model/Prefs';
import { WebDavClient } from '../services/WebDavClient';

/**
 * 设置页：WebDAV 同步配置（服务器 / 用户名 / 密码）+ 连接测试。
 */
@Entry
@Component
struct Settings {
  @State server: string = '';
  @State username: string = '';
  @State password: string = '';
  @State testResult: string = '';

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    Prefs.load(ctx).then((cfg) => {
      this.server = cfg.server;
      this.username = cfg.username;
      this.password = cfg.password;
    }).catch(() => {
    });
  }

  private async saveAndTest(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    await Prefs.save(ctx, { server: this.server, username: this.username, password: this.password });
    this.testResult = '配置已保存，测试连接…';
    const client = new WebDavClient(this.server, this.username, this.password);
    try {
      const r = await client.testConnection();
      this.testResult = `连接成功：${r}`;
    } catch (e) {
      this.testResult = `连接失败：${(e as Error).message}`;
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Button('‹ 返回')
          .backgroundColor('#FFFFFF').fontColor('#1A1B1C').fontSize(14).height(36)
          .onClick(() => {
            router.back();
          })
        Blank()
        Text('同步设置').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A1B1C')
        Blank()
      }
      .width('100%').padding({ left: 12, right: 12, top: 8 })

      TextInput({ text: this.server, placeholder: 'WebDAV 服务器地址，如 https://dav.example.com' })
        .fontSize(14).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10).height(46).width('100%')
        .onChange((v: string) => {
          this.server = v;
        })

      TextInput({ text: this.username, placeholder: '用户名' })
        .fontSize(14).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10).height(46).width('100%')
        .onChange((v: string) => {
          this.username = v;
        })

      TextInput({ text: this.password, placeholder: '密码' })
        .fontSize(14).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10).height(46).width('100%')
        .type(InputType.Password)
        .onChange((v: string) => {
          this.password = v;
        })

      Button('保存并测试连接')
        .width('100%').height(44)
        .backgroundColor('#9BBBF4').fontColor('#1A1B1C').fontSize(14)
        .onClick(() => {
          this.saveAndTest();
        })

      if (this.testResult.length > 0) {
        Text(this.testResult).fontSize(12).fontColor('#6B7280')
      }

      Text('说明：使用 WebDAV 同步，云端为 .md 文件（标题.md），与原版易码云端格式兼容；'
        + '首次同步将从云端拉取全部笔记（云端优先策略）。')
        .fontSize(11).fontColor('#9AA0A6').lineHeight(16)
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
    .padding({ left: 12, right: 12, bottom: 12 })
  }
}
