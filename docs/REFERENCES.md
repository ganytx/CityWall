# 公开参考资料

## Agent 工作流

- **AGENTS.md 开放格式**。将常驻的项目说明、工程约定和验证方式写进仓库根目录的 `AGENTS.md`。本包把阶段任务和参数表放在有明确入口的独立文档。 [AGENTS.md](https://agents.md/)
- **OpenAI 的 Codex 项目指令指南**。指南说明了 `AGENTS.md` 的发现方式和目录作用范围。项目使用标准文件名，`README.md` 也给出手动要求 AI 阅读项目规则的方法。 [Custom instructions with AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
- **Claude Code 官方实践**。先读相关文件并形成计划，明确目标和验收方式，使常驻指令保持简洁。项目把这套方法用于梳理用户的大方向、按当前任务提问和汇报。 [Best practices for Claude Code](https://code.claude.com/docs/en/best-practices) · [Claude Code: Best practices for agentic coding](https://www.anthropic.com/research/claude-code-best-practices)
- **OpenAI Cookbook 的执行计划示例**。持续更新任务进度、关键决定和可观察的验收条件，便于从新会话接续。本包将这些做法用于任务计划、决策记录和验收记录。 [Using PLANS.md for multi-hour problem solving](https://developers.openai.com/cookbook/articles/codex_exec_plans)

本项目的运行和验收由用户执行。AI 使用静态核对，并把验收条件写成可在 Godot 中手动执行的步骤。

## Godot 工程实践

- **项目和场景组织**。Godot 文档介绍把专用资源与相关场景就近组织，以及为场景和模块分配清晰职责。本包以此组织候选模块索引，真实路径随开发登记。 [Project organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html) · [Scene organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html)
- **Inspector 与资源配置**。GDScript 的 `@export` 可让属性显示在 Inspector 中并存入其所属资源。Godot 的 `Resource` 可作为配置的数据容器。项目确定语言和结构后，可据此选定调参入口。 [GDScript exported properties](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_exports.html) · [Resources](https://docs.godotengine.org/en/stable/tutorials/scripting/resources.html)
- **版本控制**。若项目采用 Git，Godot 的官方说明可用于核对项目文件和生成文件的版本管理方式。 [Version control systems](https://docs.godotengine.org/en/stable/tutorials/best_practices/version_control_systems.html)

Godot 链接指向官方稳定版文档。使用具体 API 时，以项目实际安装的 Godot 4 小版本对应文档为准。
