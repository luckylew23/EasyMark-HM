/**
 * 笔记数据模型。
 *
 * 字段对齐原版易码的云端同步格式：
 * - 云端文件名 = 标题[@tag1@tag2].md（原版 m14308/m14309）
 * - 内容为纯 Markdown 正文，图片引用 ![](assets/xxx)
 * - name 字段 = 云端文件名，作为同步关联键（本地 id 与云端文件名的映射）
 */
export class Note {
  id: string = '';
  name: string = '';
  title: string = '';
  tags: string[] = [];
  content: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;
  isDeleted: boolean = false;

  constructor(id: string = '', name: string = '', title: string = '', tags: string[] = [],
    content: string = '', createdAt: number = 0, updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.title = title;
    this.tags = tags;
    this.content = content;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }
}
