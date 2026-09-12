import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Note } from '../model/Note';
import { NoteStore } from '../model/NoteStore';

/**
 * 编辑器页。
 * 新建时标题默认 = 当天日期（如 2026-09-13），可修改后保存。
 */
@Entry
@Component
struct Editor {
  @State noteId: string = '';
  @State title: string = '';
  @State content: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, string>;
    if (params && params['id']) {
      this.noteId = params['id'];
      const ctx = getContext(this) as common.UIAbilityContext;
      NoteStore.getInstance().init(ctx).then(() => {
        return NoteStore.getInstance().getById(this.noteId);
      }).then((n: Note | undefined) => {
        if (n) {
          this.title = n.title;
          this.content = n.content;
        }
      }).catch(() => {
      });
    }
  }

  private saveAndBack(): void {
    const t = this.title.trim();
    const ctx = getContext(this) as common.UIAbilityContext;
    NoteStore.getInstance().init(ctx).then(() => {
      return NoteStore.getInstance().save(this.noteId, t.length > 0 ? t : '未命名', this.content);
    }).then(() => {
      router.back();
    }).catch(() => {
    });
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button('‹ 返回')
          .backgroundColor('#FFFFFF').fontColor('#1A1B1C').fontSize(14).height(36)
          .onClick(() => {
            router.back();
          })
        Blank()
        Button('保存')
          .backgroundColor('#52C41A').fontColor('#FFFFFF').fontSize(14).height(36)
          .onClick(() => {
            this.saveAndBack();
          })
      }
      .width('100%').padding({ left: 12, right: 12, top: 8 })

      TextInput({ text: this.title, placeholder: '标题（默认当天日期，可修改）' })
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10).height(48).width('100%')
        .onChange((v: string) => {
          this.title = v;
        })

      TextArea({ text: this.content, placeholder: '正文，Markdown 语法' })
        .fontSize(15).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10)
        .layoutWeight(1).width('100%')
        .onChange((v: string) => {
          this.content = v;
        })
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
    .padding({ left: 12, right: 12, bottom: 12 })
  }
}
