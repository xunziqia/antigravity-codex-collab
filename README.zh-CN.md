# Antigravity-Codex-Collab

[English](./README.md) | **简体中文**

无需 MCP、无需重框架——只靠 **1 个轻量加固脚本（`codex-run`）+ 1 份按需灵活 Skill（`codex-collab`）**，让 **Antigravity** 与本地 **Codex CLI** 在项目任意阶段自由协作：方案辩论、只读参谋、独立代码审查、会话分叉排障，或委托写代码与独立验收。

## 一行命令安装

```bash
curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash
```

安装脚本会自动完成以下操作并进行本机环境自检：
- 安装执行封装脚本到 `~/.local/bin/codex-run`（`chmod 755`）
- 安装全局 Skill 到 `~/.gemini/config/skills/codex-collab/SKILL.md`（Antigravity 自动发现，无需额外注册）

> **更新**：直接重新运行上面的安装命令即可覆盖更新。
>
> **指定版本/分支安装**：
> ```bash
> curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --ref main
> ```

### 其他安装方式

- **克隆后本地安装**：
  ```bash
  git clone https://github.com/xunziqia/antigravity-codex-collab.git
  cd antigravity-codex-collab
  ./install.sh
  ```
- **直接让 Antigravity 帮你装**：把本仓库地址贴给 Antigravity，说「按 README 帮我安装并验证环境」。

验证安装：

```bash
~/.local/bin/codex-run --help
```

---

## 使用前提

- 已安装 **Antigravity**；
- 已安装并登录本地 **Codex CLI**（支持 `codex exec` / `resume` / `fork` / `review`）；
- 若需要委托 Codex 修改文件，本机 `~/.codex/config.toml` 需允许非交互写入，例如：
  ```toml
  sandbox_mode = "workspace-write"
  ```
  （纯只读参谋 `--read-only` 和 `--review` 无需开启写入权限）；
- 系统环境：原生支持 **macOS / Linux**，Windows 用户请在 **WSL** 下使用。

---

## 协作方式（按需唤醒，不写死剧本）

`codex-collab` **不会在普通任务里擅自触发**，仅在你提到 Codex / GPT 协作、要求交叉审查/第二意见，或可信项目的 `GEMINI.md` 开启时激活。

唤醒后按以下优先级决定协作方式：

1. **你的 Prompt 最高优先**：你一句话说清怎么配合（比如“先拉 Codex 只读辩论架构”“你写代码让它 review”“你规划它写”），直接照办。
2. **可信项目的 `GEMINI.md` 次优先**：若项目已约定默认协作风格或默认模型/思考强度，且你当次未覆盖，直接沿用。
3. **未指定分工 → 开工前问一次**：提供 4 套快捷预设 + 自定义（中途随时可一句话切换）：
   - **动态结对**：不固定角色，由 Antigravity 视阶段决定只读咨询、方案对抗、分叉排障、互审或委托写代码；
   - **规划-执行分离**：Antigravity 只读规划与验收 diff，Codex 负责写代码；
   - **主写 + 互审**：Antigravity 直接写代码，Codex 负责 `--review` 与挑刺；
   - **纯只读参谋**：Codex 全程只读不改文件，专职方案挑刺与排障第二意见；
   - **自定义**：任意临时分工。
4. **未指定模型与思考强度 → 首次调用 Codex 前先问一次**：默认推荐沿用 `~/.codex/config.toml`，同时支持按需指定 `-m <MODEL>` 与 `-e <EFFORT>`；确认一次后，同一任务后续轮次直接沿用。

### 示例触发说法

- 「用 `codex-collab` 一起做这个功能」
- 「使用纯只读参谋，让 Codex 给这个架构方案挑挑刺」
- 「我刚改完这块代码，用 `codex-collab` 让 Codex 做个独立 review」
- 「按规划-执行分离模式，用 `gpt-6.3-astra` + `high` 思考强度实现这个需求」

### 单项目默认开启（可选）

在目标仓库根目录的 `GEMINI.md` 中添加一行即可：

```markdown
本项目默认启用 `codex-collab` 技能（偏好动态结对，默认沿用 `~/.codex/config.toml` 模型配置）。
```

> **注意**：不要把 Antigravity 专属的协作编排规则写进 `AGENTS.md`，因为 Codex CLI 也会自动读取 `AGENTS.md` 导致角色混乱。`AGENTS.md` 仅放共享的项目事实（技术栈、目录、测试命令）。

---

## `codex-run` 核心能力

| 选项 | 说明 |
| :--- | :--- |
| `--read-only`, `--ro` | 强制以 `-s read-only` 运行（覆盖全局可写配置，禁止 `--codex-arg` 提权绕过），且不覆盖主线 `last_session_id` |
| `--review` | 执行只读代码审查（默认 `--uncommitted`；支持 `--codex-arg --base/--commit` 或自定义审查提示词），不覆盖 `last_session_id` |
| `--resume` | 续跑当前项目最近一次成功的可写主线会话 |
| `--session`, `-s <UUID>` | 显式续跑或配合 `--fork` 分叉指定会话（强制 UUID 校验，防止静默退化为新会话），不修改 `last_session_id` |
| `--fork` | 从已有项目上下文分叉新会话（支持叠加 `--read-only`） |
| `-m`, `--model <MODEL>` | 临时覆盖模型（不传则继承 `~/.codex/config.toml`） |
| `-e`, `--effort <LEVEL>` | 临时覆盖思考强度：`none\|minimal\|low\|medium\|high\|xhigh\|max` |
| `-i`, `--image <FILE>` | 附带图片/截图（可重复；不适用于 `--review`） |
| `-q`, `--quiet` | 静默流式日志，仅输出最终回复与 `CODEX_RUN_SUMMARY`（完整日志仍落盘） |
| `--codex-arg <ARG>` | 透传额外原生参数给 `codex`（可重复使用） |

### 内置工程与安全特性

- **只读沙箱闭环**：`--read-only` / `--review` 下自动拦截 `--yolo`、`--dangerously-bypass-*`、`-s`/`-a`、`--trust`、`--worktree` 及修改 `sandbox`/`approval` 的 `-c` 参数。
- **主线会话防串线**：`last_session_id` 采用原子写入，仅在可写主线新任务成功完成后更新；只读咨询、review、fork、显式 `--session` 及失败任务均不会覆盖或清除它。
- **超时中断干净回收**：无论是否开启 `-q`，收到 `SIGINT`/`SIGTERM` 都会立即中断并递归终止整个子进程树（`TERM` 后限时兜底 `KILL`），避免旧进程滞留继续写文件。
- **隐私与状态隔离**：状态与日志以 `umask 077` 保存在 `${XDG_STATE_HOME:-~/.local/state}/codex-run/<proj_hash>/`，不污染项目工作区；Summary 分别报告 `CODEX_EXIT_CODE` 与 `LOG_EXIT_CODE`。
- **兼容 macOS Bash 3.2 与 Linux**。

---

## 仓库结构

```text
antigravity-codex-collab/
├── README.md                        # 英文主文档
├── README.zh-CN.md                  # 简体中文文档
├── LICENSE
├── install.sh                       # 支持远程一行安装 / 本地安装 / 卸载
├── bin/
│   └── codex-run                    # 加固版 Codex CLI 封装脚本
├── skills/
│   └── codex-collab/
│       └── SKILL.md                 # Antigravity 按需协作 Skill
└── tests/
    └── test_codex_run.sh            # 离线回归、SIGTERM 与安装脚本测试
```

## 运行离线测试

```bash
./tests/test_codex_run.sh
```

## 卸载

一行命令卸载：

```bash
curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --uninstall
```

或在本地仓库目录运行 `./install.sh --uninstall`。

## License

[MIT](LICENSE)
