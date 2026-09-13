import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Prefs } from '../model/Prefs';
import { WebDavClient } from '../services/WebDavClient';
import { SyncEngine } from '../services/SyncEngine';

const DEFAULT_REMOTE_DIR = 'Notebook';

/**
 * 设置页：WebDAV 同步配置（服务器 / 用户名 / 密码 / 云端目录）+ 连接测试 + 立即同步。
 * 云端目录：默认 Notebook，可点「浏览」选择 Notebook 下的子目录（原版"添加仓库"语义）。
 */
@Entry
@Component
struct Settings {
  @State server: string = '';
  @State username: string = '';
  @State password: string = '';
  @State remoteDir: string = DEFAULT_REMOTE_DIR;
  @State testResult: string = '';
  @State syncing: boolean = false;

  aboutToAppear(): void {
    this.loadConfig();
  }

  onPageShow(): void {
    // 目录浏览页返回时取选择结果
    const picked = AppStorage.get<string>('remoteDirPick');
    if (picked !== undefined && picked !== null && picked.length > 0) {
      this.remoteDir = picked;
      this.saveConfig();
      AppStorage.setOrCreate('remoteDirPick', '');
    }
  }

  private loadConfig(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    Prefs.load(ctx).then((cfg) => {
      this.server = cfg.server;
      this.username = cfg.username;
      this.password = cfg.password;
      this.remoteDir = cfg.remoteDir.length > 0 ? cfg.remoteDir : DEFAULT_REMOTE_DIR;
    }).catch(() => {
    });
  }

  private async saveConfig(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    await Prefs.save(ctx, {
      server: this.server,
      username: this.username,
      password: this.password,
      remoteDir: this.remoteDir
    });
  }

  private async saveAndTest(): Promise<void> {
    await this.saveConfig();
    this.testResult = '配置已保存，测试连接…';
    const client = new WebDavClient(this.server, this.username, this.password);
    try {
      const r = await client.testConnection();
      this.testResult = `连接成功：${r}`;
    } catch (e) {
      this.testResult = `连接失败：${(e as Error).message}`;
    }
  }

  private async doSync(): Promise<void> {
    await this.saveConfig();
    if (this.server.length === 0 || this.username.length === 0) {
      this.testResult = '请先填写服务器地址与用户名';
      return;
    }
    this.syncing = true;
    this.testResult = '同步中…';
    const engine = new SyncEngine(this.server, this.username, this.password, this.remoteDir);
    try {
      const report = await engine.syncAll();
      this.testResult = report;
      this.getUIContext().getPromptAction().showToast({ message: report, duration: 2500 });
    } catch (e) {
      this.testResult = `同步失败：${(e as Error).message}`;
      this.getUIContext().getPromptAction().showToast({ message: '同步失败', duration: 2000 });
    }
    this.syncing = false;
  }

  private openBrowser(): void {
    router.pushUrl({
      url: 'pages/BrowseRepo',
      params: {
        server: this.server,
        username: this.username,
        password: this.password,
        currentDir: this.remoteDir
      }
    }).catch(() => {
    });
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

      TextInput({ text: this.server, placeholder: 'WebDAV 服务器地址，如 https://dav.jianguoyun.com/dav/' })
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

      Row({ space: 8 }) {
        TextInput({ text: this.remoteDir, placeholder: `云端目录（默认 ${DEFAULT_REMOTE_DIR}）` })
          .fontSize(14).fontColor('#1A1B1C')
          .backgroundColor('#FFFFFF').borderRadius(10).height(46)
          .layoutWeight(1)
          .onChange((v: string) => {
            this.remoteDir = v;
          })
        Button('浏览')
          .height(46).width(80)
          .backgroundColor('#E1B98F').fontColor('#1A1B1C').fontSize(14)
          .onClick(() => {
            this.openBrowser();
          })
      }
      .width('100%')

      Button('保存并测试连接')
        .width('100%').height(44)
        .backgroundColor('#9BBBF4').fontColor('#1A1B1C').fontSize(14)
        .onClick(() => {
          this.saveAndTest();
        })

      Button(this.syncing ? '同步中…' : '立即同步（拉取 + 上传）')
        .width('100%').height(44)
        .backgroundColor('#94D8C3').fontColor('#1A1B1C').fontSize(14)
        .enabled(!this.syncing)
        .onClick(() => {
          this.doSync();
        })

      if (this.testResult.length > 0) {
        Text(this.testResult).fontSize(12).fontColor('#6B7280')
      }

      Text('说明：WebDAV 同步，云端为 .md 文件（标题@标签.md），与原版易码云端格式兼容。'
        + '云端目录默认 Notebook，可浏览选择其下子目录；策略：云端优先——云端新笔记自动下载，'
        + '本地新笔记自动上传；删除不传播（避免误删）；图片附件暂只做路径转换。')
        .fontSize(11).fontColor('#9AA0A6').lineHeight(16)
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
    .padding({ left: 12, right: 12, bottom: 12 })
  }
}
