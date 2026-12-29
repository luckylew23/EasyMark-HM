import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Note } from '../model/Note';
import { NoteStore } from '../model/NoteStore';

/**
 * 编辑器页。
 * - 新建时标题默认 = 当天日期（如 2026-09-13），可修改后保存
 * - Markdown 预览（Web 组件 + 内联渲染器）
 * - 图片插入（PhotoViewPicker → 沙箱 images/ 目录 → markdown 语法）
 */
@Entry
@Component
struct Editor {
  @State noteId: string = '';
  @State title: string = '';
  @State content: string = '';
  @State isPreview: boolean = false;
  @State imagesDir: string = '';
  @State copyingImage: boolean = false;
  @State pageReady: boolean = false;

  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    this.imagesDir = ctx.filesDir + '/images';
    if (!fs.accessSync(this.imagesDir)) {
      fs.mkdirSync(this.imagesDir);
    }
    const params = router.getParams() as Record<string, string>;
    if (params && params['id']) {
      this.noteId = params['id'];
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

  /** 切换预览/编辑 */
  private togglePreview(): void {
    this.isPreview = !this.isPreview;
    if (this.isPreview) {
      this.renderPreview();
    }
  }

  /** 把 markdown 注入 Web 预览（相对 images/ 路径替换为沙箱绝对路径） */
  private renderPreview(): void {
    if (!this.pageReady) {
      return;
    }
    const md = this.content.replace(/!\[([^\]]*)\]\((images\/[^)]+)\)/g,
      (m: string, alt: string, src: string): string => {
        return '![' + alt + '](' + 'file://' + this.imagesDir + '/' + src + ')';
      });
    this.webController.runJavaScript('window.renderMarkdown(' + JSON.stringify(md) + ')')
      .catch(() => {
      });
  }

  /** 选择图片 → 拷贝到沙箱 → 末尾插入 markdown 图片语法 */
  private async pickImage(): Promise<void> {
    const picker = new photoAccessHelper.PhotoViewPicker();
    const opts = new photoAccessHelper.PhotoSelectOptions();
    opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    opts.maxSelectNumber = 1;
    const result = await picker.select(opts);
    if (result.photoUris.length === 0) {
      return;
    }
    this.copyingImage = true;
    try {
      const name: string = await this.copyImage(result.photoUris[0]);
      this.content = this.content + '\n\n![' + name + '](images/' + name + ')\n';
    } finally {
      this.copyingImage = false;
    }
  }

  private async copyImage(uri: string): Promise<string> {
    const src: fs.File = await fs.open(uri, fs.OpenMode.READ_ONLY);
    try {
      // 用首块识别格式，并从首块开始写入，保留图片文件头。
      const chunk: ArrayBuffer = new ArrayBuffer(65536);
      let n: number = await fs.read(src.fd, chunk);
      const name: string = 'img_' + Date.now() + this.detectExt(chunk);
      const dst: fs.File = await fs.open(this.imagesDir + '/' + name,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        while (n > 0) {
          let written: number = 0;
          while (written < n) {
            const data: ArrayBuffer = written === 0 && n === chunk.byteLength ? chunk : chunk.slice(written, n);
            const count: number = await fs.write(dst.fd, data);
            if (count <= 0) {
              throw new Error('图片写入失败');
            }
            written += count;
          }
          n = await fs.read(src.fd, chunk);
        }
      } finally {
        await fs.close(dst);
      }
      return name;
    } finally {
      await fs.close(src);
    }
  }

  private detectExt(head: ArrayBuffer): string {
    const b = new Uint8Array(head);
    if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E && b[3] === 0x47) {
      return '.png';
    }
    if (b[0] === 0xFF && b[1] === 0xD8) {
      return '.jpg';
    }
    if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) {
      return '.gif';
    }
    if (b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46) {
      return '.webp';
    }
    if (b[0] === 0x42 && b[1] === 0x4D) {
      return '.bmp';
    }
    return '.jpg';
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
        Button(this.isPreview ? '编辑' : '预览')
          .backgroundColor('#FFFFFF').fontColor('#1A1B1C').fontSize(13).height(36)
          .onClick(() => {
            this.togglePreview();
          })
        Button('图')
          .backgroundColor('#FFFFFF').fontColor('#1A1B1C').fontSize(13).height(36)
          .enabled(!this.isPreview)
          .onClick(() => {
            this.pickImage();
          })
        Button('保存')
          .backgroundColor('#52C41A').fontColor('#FFFFFF').fontSize(14).height(36)
          .onClick(() => {
            this.saveAndBack();
          })
      }
      .enabled(!this.copyingImage)
      .width('100%').padding({ left: 12, right: 12, top: 8 })

      TextInput({ text: this.title, placeholder: '标题（默认当天日期，可修改）' })
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A1B1C')
        .backgroundColor('#FFFFFF').borderRadius(10).height(48).width('100%')
        .onChange((v: string) => {
          this.title = v;
        })

      if (this.isPreview) {
        Web({ src: $rawfile('preview.html'), controller: this.webController })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(true)
          .onPageEnd(() => {
            this.pageReady = true;
            if (this.isPreview) {
              this.renderPreview();
            }
          })
          .layoutWeight(1).width('100%')
      } else {
        TextArea({ text: this.content, placeholder: '正文，Markdown 语法' })
          .fontSize(15).fontColor('#1A1B1C')
          .backgroundColor('#FFFFFF').borderRadius(10)
          .layoutWeight(1).width('100%')
          .onChange((v: string) => {
            this.content = v;
          })
      }
    }
    .width('100%').height('100%').backgroundColor('#F4F3EE')
    .padding({ left: 12, right: 12, bottom: 12 })
  }
}
