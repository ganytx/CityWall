# 调参入口与联动

参数值以实际场景、脚本和存档为准。Inspector 已保存的场景覆盖优先于脚本默认值。世界主控把参数传给子系统，直接改子系统的初始值可能不会生效。

| 调整目标 | 入口与联动 |
| --- | --- |
| 基地及五类升级 | [progression_system.gd](../scenes/chunk_world/progression_system.gd) 的 `XP_PER_KILL`、`FIRST_XP`、`XP_STEP` 和各属性 `*_STEP`。材料 `MATERIALS` 按木、石、铜排列，乘当前类别等级。大幅加价时同时检查仓库增长能否容纳整笔费用。 |
| 领土经验 | `progression_system.gd` 的 `TERRITORY_FIRST_AREA`、`TERRITORY_AREA_STEP`、`TERRITORY_FIRST_XP`、`TERRITORY_XP_STEP` 定义起算面积、档距、首奖和奖励增量。 |
| 物流和电力耐久 | 世界主控的 `network_base_health` 和 `network_health_per_level` 控制一级耐久和每级增量。 |
| 一级属性 | [chunk_world.gd](../scenes/chunk_world/chunk_world.gd) 的 Inspector 分组和 `BASE_STORAGE_SLOTS`。效果由 `_apply_levels()` 派发，工厂缓冲区至少需装下一批。主基地回血按 `main_base_regen_per_second` 积满一点结算。 |
| 镐击 | 世界主控 `pickaxe_damage` 是一级单次扣除的耐久。成长比例来自同级城墙耐久除以一级耐久，由 `stone_wall_health` 和 `WALL_HP_STEP` 共同决定。 |
| 敌袭 | 首夜、波数上限、在场上限及基础值由世界主控配置。生命与攻击增量在升级脚本。难度倍率在 [enemy_system.gd](../scenes/chunk_world/enemy_system.gd)，难度序号属于存档协议。 |
| 树场 | 世界主控 `tree_farm_grow_seconds` 是标准周期，[farming_system.gd](../scenes/chunk_world/farming_system.gd) 的 `FOREST_SPEED` 为纯森林推进倍数。生产升级改每批数量，供电和生态决定能否推进。 |
| 经济与反馈 | [工坊](../scenes/chunk_world/base_craft_panel.gd) 的配方独立于升级费用。按钮和升级提示音在 [interface_audio.gd](../scenes/audio/interface_audio.gd)，空间声效和背景音乐各走独立入口。 |
| 物流吸取 | 世界主控的 `transporter_pickup_radius_cells` 以地面格为单位。中继站沿用格子邻域，玩家拾取优先。 |
| 世界生成与性能 | 树草密度优先读世界存档，菜单新建值在 [main_menu.gd](../scenes/main_menu/main_menu.gd)。生态参数需同步给前后台生成器。`snow_crystal_density_multiplier` 通过额外候选点增加密度。Streaming 下挂载预算受总预算约束，降低额度会延长待装时间。 |
