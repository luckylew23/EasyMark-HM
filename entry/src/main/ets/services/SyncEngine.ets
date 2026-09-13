import { NoteStore } from '../model/NoteStore';
import { Note } from '../model/Note';
import { WebDavClient, RemoteFile } from './WebDavClient';

/**
 * 云端文件名规则（对齐原版 m14308/m14309）：
 * 标题[@tag1@tag2...].md；tags 以 @ 前缀拼接，标题内 @ 不转义（原版行为）。
 */
export function buildRemoteName(title: string, tags: string[]): string {
  let base = title;
  for (const t of tags) {
    const trim = t.trim();
    if (trim.length > 0) {
      base = base + '@' + trim;
    }
  }
  return base + '.md';
}

/** 反向解析文件名 → [标题, tags]（对齐原版 m14310：split('@')，首个为标题） */
export function parseRemoteName(name: string): [string, string[]] {
  let base = name;
  if (base.endsWith('.md')) {
    base = base.substring(0, base.length - 3);
  } else if (base.endsWith('.txt')) {
    base = base.substring(0, base.length - 4);
  }
  const parts = base.split('@');
  const title = parts[0];
  const tags: string[] = [];
  for (let i = 1; i < parts.length; i++) {
    const t = parts[i].trim();
    if (t.length > 0) {
      tags.push(t);
    }
  }
  return [title, tags];
}

/** 本地 images/ ↔ 云端 assets/ 图片引用转换 */
function localizeImages(md: string): string {
  return md.replace(/!\[([^\]]*)\]\((assets\/[^)]+)\)/g, '![$1](images/$2)');
}

function cloudifyImages(md: string): string {
  return md.replace(/!\[([^\]]*)\]\((images\/[^)]+)\)/g, '![$1](assets/$2)');
}

/**
 * 同步引擎（云端优先，协议对齐原版易码）：
 * 1. PROPFIND 列目录（.md/.txt）→ 云端有本地无 → 下载；云端时间明显更新 → 覆盖本地
 * 2. 本地无云端名（新笔记）→ 上传；本地时间明显更新 → 上传覆盖
 * 安全策略（第一版）：不传播删除（本地软删不删云端、云端删除不删本地），避免误删；
 * 图片附件（assets/）暂只做路径转换，附件文件同步后续版本加入。
 */
export class SyncEngine {
  private client: WebDavClient;
  private syncRoot: string;

  constructor(server: string, username: string, password: string, remoteDir: string) {
    this.client = new WebDavClient(server, username, password);
    const dir = remoteDir.trim();
    this.syncRoot = dir.length === 0 || dir === '/' ? '' : `/${dir.replace(/^\/+|\/+$/g, '')}`;
  }

  private remotePath(name: string): string {
    return `${this.syncRoot}/${name}`;
  }

  async syncAll(): Promise<string> {
    const remote = await this.client.propfind(this.syncRoot.length > 0 ? this.syncRoot : '/');
    const remoteNotes = remote.filter((f: RemoteFile) =>
      !f.isDir && (f.name.endsWith('.md') || f.name.endsWith('.txt')));
    const local = await NoteStore.getInstance().getAll();
    let downloaded = 0;
    let updated = 0;
    let uploaded = 0;

    // 云端 → 本地（下载缺失；云端明显更新则覆盖）
    for (const rf of remoteNotes) {
      const ln = await NoteStore.getInstance().getByName(rf.name);
      if (ln === undefined) {
        const content = await this.client.downloadNote(this.remotePath(rf.name));
        const parsed = parseRemoteName(rf.name);
        await NoteStore.getInstance().insertRemote(parsed[0], parsed[1], localizeImages(content),
          rf.lastModified, rf.name);
        downloaded++;
      } else if (rf.lastModified - ln.updatedAt > 1000) {
        const content = await this.client.downloadNote(this.remotePath(rf.name));
        const parsed = parseRemoteName(rf.name);
        await NoteStore.getInstance().saveRemote(ln.id, parsed[0], parsed[1], localizeImages(content),
          rf.lastModified, rf.name);
        updated++;
      }
    }

    // 本地 → 云端（新笔记上传；本地明显更新则覆盖；标题变更生成新名）
    for (const n of local) {
      if (n.name.length === 0) {
        const name = buildRemoteName(n.title, n.tags);
        await this.client.uploadNote(this.remotePath(name), cloudifyImages(n.content));
        await NoteStore.getInstance().updateName(n.id, name);
        uploaded++;
      } else {
        const rf = remoteNotes.find((f: RemoteFile) => f.name === n.name);
        if (rf === undefined) {
          const name = buildRemoteName(n.title, n.tags);
          await this.client.uploadNote(this.remotePath(name), cloudifyImages(n.content));
          await NoteStore.getInstance().updateName(n.id, name);
          uploaded++;
        } else if (n.updatedAt - rf.lastModified > 1000) {
          await this.client.uploadNote(this.remotePath(n.name), cloudifyImages(n.content));
          uploaded++;
        }
      }
    }

    return `同步完成：新增 ${downloaded}，更新 ${updated}，上传 ${uploaded}`;
  }
}
