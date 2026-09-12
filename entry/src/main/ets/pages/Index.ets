import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Note } from '../model/Note';
import { NoteStore } from '../model/NoteStore';

/**
 * 笔记列表页（易码鸿蒙主界面）。
 * 阶段 1：RDB 持久化，数据来自本地库。
 */
@Entry
@Component
struct Index {
  @State notes: Note[] = [];

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    NoteStore.getInstance().init(ctx).then(() => {
      return NoteStore.getInstance().getAll();
    }).then((list: Note[]) => {
      this.notes = list;
    }).catch(() => {
    });
  }

  private refresh(): void {
    NoteStore.getInstance().getAll().then((list: Note[]) => {
      this.notes = list;
    }).catch(() => {
    });
  }

  private newNote(): void {
    NoteStore.getInstance().createDateTitled().then((n: Note) => {
      this.refresh();
      router.pushUrl({ url: 'pages/Editor', params: { id: n.id } });
    }).catch(() => {
    });
  }

  private openNote(id: string): void {
    router.pushUrl({ url: 'pages/Editor', params: { id: id } });
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 12 }) {
        Text('易码鸿蒙')
          .fontSize(22).fontWeight(FontWeight.Bold).fontColor('#1A1B1C')
        Blank()
        Button('设置')
          .backgroundColor('#9BBBF4').fontColor('#1A1B1C').fontSize(13).height(34)
          .onClick(() => {
            router.pushUrl({ url: 'pages/Settings' });
          })
      }
      .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 8 })

      if (this.notes.length === 0) {
        Column({ space: 8 }) {
          Text('暂无笔记').fontSize(15).fontColor('#6B7280')
          Text('点击右下角 ＋ 新建文字笔记').fontSize(13).fontColor('#9AA0A6')
        }
        .layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.notes, (item: Note) => {
            ListItem() {
              Column({ space: 4 }) {
                Text(item.title)
                  .fontSize(16).fontWeight(FontWeight.Medium).fontColor('#1A1B1C')
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                if (item.tags.length > 0) {
                  Text(item.tags.join(' ')).fontSize(12).fontColor('#6B7280')
                }
                Text(item.content.length > 0 ? item.content.substring(0, 60) : '（空笔记）')
                  .fontSize(12).fontColor('#9AA0A6')
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(12)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
            }
            .onClick(() => {
              this.openNote(item.id);
            })
          }, (item: Note) => item.id)
        }
        .layoutWeight(1).width('100%').padding({ left: 12, right: 12, top: 4, bottom: 4 })
      }

      Row() {
        Blank()
        Button('＋')
          .width(56).height(56).borderRadius(28)
          .backgroundColor('#9BBBF4').fontColor('#1A1B1C').fontSize(28)
          .onClick(() => {
            this.newNote();
          })
        Blank()
      }
      .width('100%').padding(12)
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
  }
}
