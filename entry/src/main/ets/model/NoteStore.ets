import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Note } from './Note';

const DB_NAME = 'easymark.db';
const TABLE = 'note';

/**
 * 笔记仓库（阶段 1：鸿蒙 RDB 持久化，@ohos.data.relationalStore）。
 * 表结构：id/title/content/tags(逗号分隔)/created_at/updated_at/is_deleted。
 * 删除采用软删（is_deleted=1），为阶段 2 云同步保留删除语义。
 */
export class NoteStore {
  private static instance: NoteStore | null = null;
  private store: relationalStore.RdbStore | null = null;
  private ready: Promise<void> | null = null;

  static getInstance(): NoteStore {
    if (NoteStore.instance === null) {
      NoteStore.instance = new NoteStore();
    }
    return NoteStore.instance;
  }

  /** 初始化（幂等）：建库建表 */
  init(context: common.UIAbilityContext): Promise<void> {
    if (this.ready === null) {
      this.ready = this.setup(context);
    }
    return this.ready;
  }

  private async setup(context: common.UIAbilityContext): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store = await relationalStore.getRdbStore(context, config);
    const createSql = `CREATE TABLE IF NOT EXISTS ${TABLE} (` +
      `id TEXT PRIMARY KEY, ` +
      `title TEXT NOT NULL, ` +
      `content TEXT, ` +
      `tags TEXT, ` +
      `created_at INTEGER, ` +
      `updated_at INTEGER, ` +
      `is_deleted INTEGER DEFAULT 0)`;
    await store.executeSql(createSql);
    this.store = store;
  }

  private requireStore(): relationalStore.RdbStore {
    if (this.store === null) {
      throw new Error('NoteStore 未初始化');
    }
    return this.store;
  }

  /** 全部笔记（非删除，按更新时间倒序） */
  async getAll(): Promise<Note[]> {
    const store = this.requireStore();
    const rs = await store.querySql(
      `SELECT * FROM ${TABLE} WHERE is_deleted = 0 ORDER BY updated_at DESC`);
    const list: Note[] = [];
    if (rs.goToFirstRow()) {
      do {
        list.push(this.rowToNote(rs));
      } while (rs.goToNextRow());
    }
    rs.close();
    return list;
  }

  async getById(id: string): Promise<Note | undefined> {
    const store = this.requireStore();
    const rs = await store.querySql(
      `SELECT * FROM ${TABLE} WHERE id = ? AND is_deleted = 0 LIMIT 1`, [id]);
    let note: Note | undefined = undefined;
    if (rs.goToFirstRow()) {
      note = this.rowToNote(rs);
    }
    rs.close();
    return note;
  }

  /**
   * 新建文字笔记：默认标题 = 当天日期（如 2026-09-13），进入编辑器后可修改。
   * 延续原版 v6 优化行为；同步文件名将随之成为 2026-09-13.md。
   */
  async createDateTitled(): Promise<Note> {
    const now = new Date();
    const y = now.getFullYear().toString();
    const m = (now.getMonth() + 1).toString().padStart(2, '0');
    const d = now.getDate().toString().padStart(2, '0');
    const title = `${y}-${m}-${d}`;
    const ts = now.getTime();
    const n = new Note(this.genId(), title, [], '', ts, ts);
    await this.insertNote(n);
    return n;
  }

  /** 保存（存在则更新，不存在则插入） */
  async save(id: string, title: string, content: string): Promise<void> {
    const store = this.requireStore();
    const existing = await this.getById(id);
    const ts = new Date().getTime();
    if (existing) {
      await store.executeSql(
        `UPDATE ${TABLE} SET title = ?, content = ?, updated_at = ? WHERE id = ?`,
        [title, content, ts, id]);
    } else {
      const n = new Note(id, title, [], content, ts, ts);
      await this.insertNote(n);
    }
  }

  /** 软删除 */
  async remove(id: string): Promise<void> {
    const store = this.requireStore();
    await store.executeSql(
      `UPDATE ${TABLE} SET is_deleted = 1, updated_at = ? WHERE id = ?`,
      [new Date().getTime(), id]);
  }

  private async insertNote(n: Note): Promise<void> {
    const store = this.requireStore();
    const values: relationalStore.ValuesBucket = {
      'id': n.id,
      'title': n.title,
      'content': n.content,
      'tags': n.tags.join(','),
      'created_at': n.createdAt,
      'updated_at': n.updatedAt,
      'is_deleted': n.isDeleted ? 1 : 0
    };
    await store.insert(TABLE, values);
  }

  private rowToNote(rs: relationalStore.ResultSet): Note {
    const n = new Note();
    n.id = rs.getString(rs.getColumnIndex('id'));
    n.title = rs.getString(rs.getColumnIndex('title'));
    n.content = rs.getString(rs.getColumnIndex('content'));
    const tags = rs.getString(rs.getColumnIndex('tags'));
    n.tags = tags.length > 0 ? tags.split(',') : [];
    n.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
    n.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
    n.isDeleted = rs.getLong(rs.getColumnIndex('is_deleted')) === 1;
    return n;
  }

  private genId(): string {
    return `${new Date().getTime()}_${Math.floor(Math.random() * 100000)}`;
  }
}
