# 易码鸿蒙（HarmonyEasyMark）

纯血鸿蒙原生版易码笔记（HAP），目标：**完整功能 + WebDAV 同步，脱离卓易通**。

## 背景与定位

- 原版易码（Android, me.tshine.easymark 2.2.0beta3）经逆向 + smali 优化产出 v6 APK，但**纯血鸿蒙（NEXT）无法安装 APK**。
- 本工程为鸿蒙原生重写（ArkTS / ArkUI / Stage 模型），自用场景，功能收敛到核心路径。
- 数据策略：**云端优先**——WebDAV 云端 `.md` 文件（标题.md，与原版格式兼容），首次同步全量拉取，绕开本地数据库迁移。

## 技术栈

| 层 | 选型 |
|---|---|
| 语言/框架 | ArkTS + ArkUI（API 22，HarmonyOS 6.0.2 SDK） |
| 应用模型 | Stage（EntryAbility） |
| 持久化 | 阶段 1：@ohos.data.relationalStore（RDB） |
| 设置 | @ohos.data.preferences |
| 网络 | @ohos.net.http（WebDAV 客户端自封装） |

## 功能分期

| 阶段 | 内容 | 状态 |
|---|---|---|
| 0 | 工程骨架：配置 + 数据模型 + 列表/编辑/设置页 + WebDAV 客户端骨架 | ✅ |
| 1 | RDB 持久化（relationalStore）+ Markdown 预览（Web 组件）+ 图片插入（PhotoViewPicker） | ✅ 已真机验证 |
| 2 | WebDAV 同步（PROPFIND 列目录 / 全量拉取 / 增量上传 / 冲突处理） | ⏳ |
| 3 | 手势密码（顺带修复原版明文遗留）、分享导入、快捷方式、真机回归 | ⏳ |

## 已知技术风险（阶段 2 需解决）

- **PROPFIND**：鸿蒙 `http.RequestMethod` 枚举不含 PROPFIND（仅 OPTIONS/GET/HEAD/POST/PUT/DELETE/TRACE/CONNECT）。
  候选方案：①运行时验证字符串 method ②`@ohos/axios` 自定义 method ③`X-HTTP-Method-Override`
  ④原生 socket 手写请求。真机/模拟器验证后定案。

## 构建

```bash
cd HarmonyEasyMark
/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug --no-daemon
```

产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`

## 真机安装前置（用户侧）

1. 华为开发者账号（AppGallery Connect），创建应用获取 bundleName 对应证书/Profile
2. 设备开启开发者模式，hdc 连接（USB 或无线）
3. DevEco Studio 自动签名或手动配置 signingConfigs

## 目录结构

```
HarmonyEasyMark/
├── AppScope/                  # 应用级配置（bundleName/图标/名称）
├── entry/src/main/
│   ├── module.json5           # 模块配置（设备类型：phone/tablet/2in1）
│   └── ets/
│       ├── entryability/      # EntryAbility
│       ├── pages/             # Index（列表）/ Editor / Settings
│       ├── model/             # Note / NoteStore / Prefs
│       └── services/          # WebDavClient
└── build-profile.json5        # 工程构建配置
```

## 版本记录

- 2026-09-12 · v1.0.0（阶段 0 骨架）
