import { Note } from './Note';

/**
 * 笔记仓库（阶段 0：内存版，用于跑通交互闭环）。
 * 阶段 1 将替换为鸿蒙 RDB 持久化（@ohos.data.relationalStore）。
 */
export class NoteStore {
  private static instance: NoteStore | null = null;
  private notes: Note[] = [];

  static getInstance(): NoteStore {
    if (NoteStore.instance === null) {
      NoteStore.instance = new NoteStore();
    }
    return NoteStore.instance;
  }

  getAll(): Note[] {
    return this.notes;
  }

  getById(id: string): Note | undefined {
    for (const n of this.notes) {
      if (n.id === id) {
        return n;
      }
    }
    return undefined;
  }

  /**
   * 新建文字笔记：默认标题 = 当天日期（如 2026-09-12），进入编辑器后可修改。
   * 与原版 v6 优化行为一致；同步文件名将随之成为 2026-09-12.md。
   */
  createDateTitled(): Note {
    const now = new Date();
    const y = now.getFullYear().toString();
    const m = (now.getMonth() + 1).toString().padStart(2, '0');
    const d = now.getDate().toString().padStart(2, '0');
    const title = `${y}-${m}-${d}`;
    const ts = now.getTime();
    const n = new Note(this.genId(), title, [], '', ts, ts);
    this.notes.unshift(n);
    return n;
  }

  save(id: string, title: string, content: string): void {
    const n = this.getById(id);
    const ts = new Date().getTime();
    if (n) {
      n.title = title;
      n.content = content;
      n.updatedAt = ts;
    } else {
      this.notes.unshift(new Note(id, title, [], content, ts, ts));
    }
  }

  remove(id: string): void {
    this.notes = this.notes.filter((n: Note) => n.id !== id);
  }

  private genId(): string {
    return `${new Date().getTime()}_${Math.floor(Math.random() * 100000)}`;
  }
}
