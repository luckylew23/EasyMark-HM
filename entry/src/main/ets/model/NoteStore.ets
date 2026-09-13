import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Note } from './Note';

const DB_NAME = 'easymark.db';
const TABLE = 'note';

/**
 * 笔记仓库（鸿蒙 RDB 持久化）。
 * 表结构：id/name/title/content/tags(逗号分隔)/created_at/updated_at/is_deleted。
 * - name = 云端文件名（标题@tags.md），同步关联键
 * - 删除采用软删（is_deleted=1）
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

  /** 初始化（幂等）：建库建表 + 旧库列兼容 */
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
      `name TEXT DEFAULT '', ` +
      `title TEXT NOT NULL, ` +
      `content TEXT, ` +
      `tags TEXT, ` +
      `created_at INTEGER, ` +
      `updated_at INTEGER, ` +
      `is_deleted INTEGER DEFAULT 0)`;
    await store.executeSql(createSql);
    // 旧库兼容：无 name 列则补充
    const hasName = await this.columnExists(store, 'name');
    if (!hasName) {
      await store.executeSql(`ALTER TABLE ${TABLE} ADD COLUMN name TEXT DEFAULT ''`);
    }
    this.store = store;
  }

  private async columnExists(store: relationalStore.RdbStore, column: string): Promise<boolean> {
    const rs = await store.querySql(`PRAGMA table_info(${TABLE})`);
    let found = false;
    if (rs.goToFirstRow()) {
      do {
        if (rs.getString(rs.getColumnIndex('name')) === column) {
          found = true;
        }
      } while (rs.goToNextRow());
    }
    rs.close();
    return found;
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
    return this.resultToNotes(rs);
  }

  async getById(id: string): Promise<Note | undefined> {
    const store = this.requireStore();
    const rs = await store.querySql(
      `SELECT * FROM ${TABLE} WHERE id = ? AND is_deleted = 0 LIMIT 1`, [id]);
    const list = this.resultToNotes(rs);
    return list.length > 0 ? list[0] : undefined;
  }

  async getByName(name: string): Promise<Note | undefined> {
    const store = this.requireStore();
    const rs = await store.querySql(
      `SELECT * FROM ${TABLE} WHERE name = ? AND is_deleted = 0 LIMIT 1`, [name]);
    const list = this.resultToNotes(rs);
    return list.length > 0 ? list[0] : undefined;
  }

  /** 新建文字笔记：默认标题 = 当天日期（如 2026-09-13），进入编辑器后可修改 */
  async createDateTitled(): Promise<Note> {
    const now = new Date();
    const y = now.getFullYear().toString();
    const m = (now.getMonth() + 1).toString().padStart(2, '0');
    const d = now.getDate().toString().padStart(2, '0');
    const title = `${y}-${m}-${d}`;
    const ts = now.getTime();
    const n = new Note(this.genId(), '', title, [], '', ts, ts);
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
      const n = new Note(id, '', title, [], content, ts, ts);
      await this.insertNote(n);
    }
  }

  /** 同步专用：插入远端笔记 */
  async insertRemote(title: string, tags: string[], content: string,
    updatedAt: number, name: string): Promise<void> {
    const n = new Note(this.genId(), name, title, tags, content, updatedAt, updatedAt);
    await this.insertNote(n);
  }

  /** 同步专用：用云端内容覆盖本地笔记（标题/tags/内容/时间/云端名） */
  async saveRemote(id: string, title: string, tags: string[], content: string,
    updatedAt: number, name: string): Promise<void> {
    const store = this.requireStore();
    await store.executeSql(
      `UPDATE ${TABLE} SET title = ?, tags = ?, content = ?, updated_at = ?, name = ? WHERE id = ?`,
      [title, tags.join(','), content, updatedAt, name, id]);
  }

  /** 同步专用：记录本地笔记的云端文件名 */
  async updateName(id: string, name: string): Promise<void> {
    const store = this.requireStore();
    await store.executeSql(
      `UPDATE ${TABLE} SET name = ? WHERE id = ?`, [name, id]);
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
      'name': n.name,
      'title': n.title,
      'content': n.content,
      'tags': n.tags.join(','),
      'created_at': n.createdAt,
      'updated_at': n.updatedAt,
      'is_deleted': n.isDeleted ? 1 : 0
    };
    await store.insert(TABLE, values);
  }

  private resultToNotes(rs: relationalStore.ResultSet): Note[] {
    const list: Note[] = [];
    if (rs.goToFirstRow()) {
      do {
        const n = new Note();
        n.id = rs.getString(rs.getColumnIndex('id'));
        n.name = rs.getString(rs.getColumnIndex('name'));
        n.title = rs.getString(rs.getColumnIndex('title'));
        n.content = rs.getString(rs.getColumnIndex('content'));
        const tags = rs.getString(rs.getColumnIndex('tags'));
        n.tags = tags.length > 0 ? tags.split(',') : [];
        n.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
        n.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
        n.isDeleted = rs.getLong(rs.getColumnIndex('is_deleted')) === 1;
        list.push(n);
      } while (rs.goToNextRow());
    }
    rs.close();
    return list;
  }

  private genId(): string {
    return `${new Date().getTime()}_${Math.floor(Math.random() * 100000)}`;
  }
}
