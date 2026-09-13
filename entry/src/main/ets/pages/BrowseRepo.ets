import { router } from '@kit.ArkUI';
import { WebDavClient, RemoteFile } from '../services/WebDavClient';

interface BrowseParams {
  server?: string;
  username?: string;
  password?: string;
  currentDir?: string;
}

/**
 * 云端目录浏览选择（原版"添加仓库"目录选择语义）。
 * 用 PROPFIND 列出当前路径下的子目录，逐级进入，选择后回传路径。
 */
@Entry
@Component
struct BrowseRepo {
  @State server: string = '';
  @State username: string = '';
  @State password: string = '';
  @State path: string = '';
  @State dirs: string[] = [];
  @State loading: boolean = false;
  @State message: string = '';
  private client: WebDavClient | null = null;

  aboutToAppear(): void {
    const p = router.getParams() as BrowseParams;
    this.server = (p && p.server) ? p.server : '';
    this.username = (p && p.username) ? p.username : '';
    this.password = (p && p.password) ? p.password : '';
    this.path = (p && p.currentDir) ? p.currentDir : '';
    this.client = new WebDavClient(this.server, this.username, this.password);
    this.refresh();
  }

  private async refresh(): Promise<void> {
    if (this.client === null) {
      return;
    }
    this.loading = true;
    this.message = '';
    this.dirs = [];
    try {
      const remotePath = '/' + this.path;
      const files = await this.client.propfind(remotePath);
      const list: string[] = [];
      for (const f of files) {
        if (f.isDir && f.name.length > 0 && f.name !== '.' && f.name !== '..') {
          list.push(f.name);
        }
      }
      list.sort();
      this.dirs = list;
      if (list.length === 0) {
        this.message = '该目录下没有子目录';
      }
    } catch (e) {
      this.message = `读取失败：${(e as Error).message}`;
    }
    this.loading = false;
  }

  private enterDir(name: string): void {
    this.path = this.path.length === 0 ? name : `${this.path}/${name}`;
    this.refresh();
  }

  private goUp(): void {
    const idx = this.path.lastIndexOf('/');
    if (idx >= 0) {
      this.path = this.path.substring(0, idx);
    } else {
      this.path = '';
    }
    this.refresh();
  }

  private choose(): void {
    AppStorage.setOrCreate('remoteDirPick', this.path);
    router.back();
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
        Text('选择云端目录').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A1B1C')
        Blank()
      }
      .width('100%').padding({ left: 12, right: 12, top: 8 })

      Row({ space: 8 }) {
        Text(this.path.length > 0 ? `📁 ${this.path}` : '📁 /')
          .fontSize(14).fontColor('#1A1B1C').layoutWeight(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).maxLines(1)
        if (this.path.length > 0) {
          Button('上一级')
            .height(36).fontSize(13)
            .backgroundColor('#FFFFFF').fontColor('#1A1B1C')
            .onClick(() => {
              this.goUp();
            })
        }
      }
      .width('100%').padding({ left: 4, right: 4 })

      if (this.loading) {
        Row() {
          LoadingProgress().width(24).height(24)
          Text('加载中…').fontSize(13).fontColor('#6B7280').margin({ left: 8 })
        }
        .width('100%').justifyContent(FlexAlign.Center).padding(24)
      } else {
        List({ space: 4 }) {
          ForEach(this.dirs, (name: string) => {
            ListItem() {
              Row({ space: 10 }) {
                Text('📂').fontSize(18)
                Text(name).fontSize(15).fontColor('#1A1B1C').layoutWeight(1)
                Text('›').fontSize(18).fontColor('#9AA0A6')
              }
              .width('100%').padding(12)
              .backgroundColor('#FFFFFF').borderRadius(10)
              .onClick(() => {
                this.enterDir(name);
              })
            }
          }, (name: string) => name)
        }
        .layoutWeight(1).width('100%')
      }

      if (this.message.length > 0) {
        Text(this.message).fontSize(12).fontColor('#9AA0A6')
      }

      Button('选择当前目录')
        .width('100%').height(46)
        .backgroundColor('#94D8C3').fontColor('#1A1B1C').fontSize(15)
        .onClick(() => {
          this.choose();
        })
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
    .padding({ left: 12, right: 12, bottom: 12 })
  }
}
