/**
 * 笔记数据模型。
 *
 * 字段对齐原版易码的云端同步格式（标题 + tags + Markdown 正文，
 * 云端文件名 = 标题.md，参考原版 m14308 行为）。
 * 阶段 2 实现 WebDAV 同步时，按原版序列化细节精调。
 */
export class Note {
  id: string = '';
  title: string = '';
  tags: string[] = [];
  content: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;
  isDeleted: boolean = false;

  constructor(id: string = '', title: string = '', tags: string[] = [], content: string = '',
    createdAt: number = 0, updatedAt: number = 0) {
    this.id = id;
    this.title = title;
    this.tags = tags;
    this.content = content;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }
}
