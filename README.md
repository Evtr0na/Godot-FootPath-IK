# FootPath · Godot 预测足部 IK

FootPath IK 在抬脚时预测下一步的落点，沿途采样地形高度来规划越障轨迹，落脚后把支撑点锁定在地面或移动平台上。可以自由操控机器人，也可以逐帧查看自动演示中的脚踝轨迹、骨盆修正和预测落点。

![白盒测试场中的机器人、连续低栏、楼梯和移动平台](docs/whitebox.png)

## 快速开始

1. 使用 **Godot 4.7.2** 导入仓库根目录的 `project.godot`。工程使用 GDScript 和 GL Compatibility，自带机器人、动画和碰撞地形，无需额外插件。
2. 按 **F5** 进入白盒场，按住鼠标左键引导角色。点击底部区域标签可以直接切换场地。
3. 按 **I** 显示 IK 轨迹，按 **T** 慢放。按 **F1** 进入自动奔跑演示，再按一次返回白盒场。

[白盒场操作](PLAYGROUND.md) · [奔跑测试](RUNNING.md) · [动态障碍](DYNAMIC.md) · [弯道楼梯](TURNS.md) · [直线验证](VALIDATION.md)

## 自由操控白盒场

默认场景 `park/yard.tscn` 包含低栏、双向楼梯、组合斜坡、错落方块、绕桩挡墙和移动平台。左键点地或按住移动，右键拖动镜头，滚轮缩放。手柄使用双摇杆，RT 冲刺，A 跳跃。点击下方场地标签或按数字 1 至 6 可传送。界面右上角有操作帮助。详细按键、场地和自动测试见 [白盒测试场](PLAYGROUND.md)。

## 自动奔跑演示

在白盒场按 **F1** 可进入 `running/lab.tscn`，机器人在移动的倾斜平台上跑步、转弯、跨过移动横杆，再沿原路折返。六段跑道自动轮播。

**先按 6 和 9 选中 180° 弯道与 4.8 m/s 跑速，再按 Z 让机器人在横杆附近折返。** 按 S 慢放，空格暂停，英文句号逐帧。浅绿色是落脚目标，黄色是地形包络，蓝色是脚踝轨迹。画面右上方可以看出单脚支撑、双脚腾空和转身。青色标杆固定在世界空间，便于观察平台运动。

| 奔跑操作 | 功能 |
|---|---|
| 1 至 6 或方向键 | 选择 30°、60°、90°、120°、150°、180° 弯道 |
| 7、8、9 或顶部速度按钮 | 选择 2.4、3.6、4.8 m/s，重跑本段。选择自动换速可恢复按路段轮换 |
| X | 当前时刻发出反向指令。下一物理帧改向，身体用约 0.28 秒转身 |
| Z、V | 切换终点与栏边折返、开关自动折返 |
| P | 移动平台和固定平台对照 |
| Q、F、G | 左右镜像、切换上下坡、循环坡度 |
| S、空格、英文句号 | 0.35 倍慢放、暂停与继续、前进一帧 |
| 鼠标拖动、滚轮、R | 旋转相机、缩放、重播当前路段 |
| D、H | 开关轨迹、隐藏整个面板 |
| A | 进入步行与急转测试。步行场景中按 B 返回奔跑 |

跑步使用独立的 `RunningFootIK`，继承预测足部修改器并复用双骨骼求解和动态障碍包络。支撑位置、朝向存储在移动平台的局部空间，转身会取消旧落点。具体数据、适用范围和测试方法见 [跑步测试报告](RUNNING.md)。

## 步行场景

从奔跑场景按 **A** 进入 `predictive/dynamic_lab.tscn`。六个独立坡道依次测试 30°、60°、90°、120°、150° 和 180° 转向，每段约 3.3 秒。角色在摆动脚悬空时进入弯道，一边转弯一边跨过移动的橙色横杆。按 **A** 切到原有弯道楼梯，按 **T** 切到直线。模型、骨架和路线在运行时生成，编辑器中可选中 **Walker → PredictiveFootIK** 查看配置。左上角图例中，黄线是地形高度包络，蓝线是脚踝运动轨迹，绿环是未来落点。右上角显示原始动画的抬脚量和骨盆相对角色基准的高度修正。

**建议先按 6 看掉头。** 用 M 切换横移和升降横杆，用 Q、F、G 对比同一转角在不同方向和坡度下的表现。到横杆附近按空格暂停，再用英文句号键逐帧检查脚尖与脚跟。W 让角色停步，横杆仍会运动。空格会同时冻结角色与障碍。

| 操作 | 功能 |
|---|---|
| A、顶部场景按钮 | 急转测试与弯道楼梯之间切换。从直线按 A 进入急转测试 |
| T | 从两种弯道进入直线，从直线进入弯道楼梯 |
| 1 至 6、方向键、底部按钮 | 跳到相应转角或路段 |
| Q、F、G | 左右镜像、反转坡向、在 8°／12°／16° 间切换坡度 |
| M | 切换横移和升降横杆。默认按场景交替，手动选择后沿用已选类型 |
| 空格、英文句号键 | 暂停或继续、暂停并前进一个物理帧 |
| W | 请求停步或重新起步，允许当前迈步收尾 |
| I、右上角模式按钮 | 比较预测 IK、普通贴地和原动画 |
| D、H | 切换轨迹和诊断信息、隐藏或显示整套界面 |
| 底部倍速按钮 | 循环选择 1、1.5、0.25、0.5 倍速 |
| 拖动、滚轮、R | 旋转相机、缩放、复位相机并重放当前路段 |

旧的手脚接触演示保留在 `demo/main.tscn`，打开后按 F6 单独运行。它与新的预测场景共用机器人外壳和解析双骨骼求解器。

## 步行时每一步如何计算

1. **提取动画数据**　`addons/predictive_ik/gait.gd` 在临时骨架上采样原地循环的 `Animation`，逐级计算脚踝相对骨架的姿态。每只脚记录离地高度、到下一次落地的时间、该时刻的组件空间脚位。默认采 240 个点，示例左右脚落地相隔半个周期。支撑与离地分别使用 1.5 mm 和 3 mm 的相对抬脚阈值。
2. **预测落点**　根据水平速度和绕世界 Y 轴的角速度预测落地时的骨架位置与朝向，随后把动画中的参考脚位变换到世界空间，向下探测地面。以恒定角速度积分速度向量，左右脚根据各自相对骨架的偏移走不同半径的弧线。角速度为零时按直线外推。实际剩余时间等于曲线时间除以播放倍率。限幅作用于预测位移，四分之一速时也能保留完整步距。
3. **构建包络**　`foot_path.gd` 从支撑锚点和未来落点交替发射射线。碰到立面时往内探测顶面，边缘预留抬脚余量。下楼时遇到当前踏面就从另一侧检测立面。遇到坡顶时计算两个支撑平面在行进方向的交点。新点必须沿水平方向严格向前。路径无法连通、过高或超过次数上限时清空路径并回到脚下检测。
4. **取样与支撑**　`predictive_foot_ik.gd` 将未修正脚位投影到起终点水平连线，分段插值地形高度。倒计时用于预测落点，路径进度跟随动画实际的水平运动。摆动阶段取路径和当前地面中较高的一项，再加脚踝偏移和动画抬脚量。接近落地时在 2 cm 高度带内过渡到支撑目标。支撑阶段锁定脚掌的世界空间落点和朝向。转弯时，摆动脚逐步转向预计落脚处的切线。收到停步请求后，当前摆动脚会完成已规划的一步。地面法线同时用于脚掌朝向和踝高偏移。
5. **骨盆与膝盖**　连续坡面跟随身体下方的地面，台阶使用双脚支撑高度，按髋部位置、腿长及目标水平距离约束抬升。下坡时提前评估下一步的可达高度。在世界空间平滑支撑高度后，减去当前骨架基准。先调整骨盆，再将双脚解到绝对目标。两套目标共用一个修改器，避免重复叠加 IK。
6. **额外的脚底保护**　摆动阶段在脚跟到脚尖间追加五个探测点，短距离越障时延后脚尖的前移或提前让脚跟越过边缘。转弯时再按鞋底半宽 `sole_half_width` 在内外侧各增加九个探测点。脚掌保持刚性，未加入独立脚趾关节求解。

## 接到自己的角色

复制整个 `addons/predictive_ik/`，以及 `addons/envelope_ik/two_bone.gd`，保留相同的 res 路径。也可以直接复制本工程的 `addons` 目录。无需在项目设置中启用 EditorPlugin。

- 在 `Skeleton3D` 下添加 `PredictiveFootIK`。将 `pelvis_bone` 设成骨盆，`tip_names` 按右脚、左脚填写。每只脚向上两级必须依次是小腿、大腿。骨盆须为两腿共同祖先。不要同时开启其他驱动相同腿链的修改器。
- 使用米制、Y 向上，示例角色面向 +Z。将足底朝向和腿部折弯方向校准到角色。若角色面向 −Z，通常将 `motion_axis` 和两侧 `knee_directions` 的前向改成 −Z。若脚骨本地轴与脚掌不一致，用 `sole_frames` 指定脚掌坐标系在脚骨局部空间中的旋转。示例的脚踝离底 0.115 m，前后长度分别为 0.25 m 和 0.143 m，半宽 0.114 m。不要直接照搬 UE 示例的厘米数。
- 把可踩的 `StaticBody3D` 加入 `terrain_mask`。示例中第 1 层是步道，第 2 层是障碍。角色控制器只沿步道前进，脚部同时查询两层。让人物自身碰撞体位于其他层，或将其 RID 加入 `ik.terrain.exclude`。
- 动画使用与当前骨架匹配的原地循环走路片段，骨骼轨道路径应包含骨名。根据实际素材调整 `bind_clip` 第三个参数的近地容差。示例动画的脚底基本无噪声，使用 0.00005 m。动作捕捉素材可以从 0.002 m 开始调。先确认每只脚在 `ik.gait.feet[i].events` 中有正确落地帧。
- 将动画时钟、位移、速度和求解安排在同一个物理帧。修改器的 `prepare` 读取本帧未修正的姿势，并在物理线程安全的阶段发出全部射线。骨盆和腿部写入由 Godot 的 `SkeletonModifier3D` 回调完成。要读最终姿势，请监听 `skeleton_updated`。

下面是单动画接入示例。将脚本挂在有 Walker 子节点的角色上，并由移动控制器提供世界水平速度 `velocity_ws`、绕世界 Y 轴的有符号角速度 `yaw_rate`（弧度每秒，默认零）、`walking`、`grounded` 和与动画同步的时钟。完整运行示例在 `predictive/lab.gd`。

```gdscript
extends Node3D

@export var walk: Animation
@onready var rig: Skeleton3D = $Walker
@onready var ik: PredictiveFootIK = $Walker/PredictiveFootIK

var clock := 0.0
var play_rate := 1.0
var velocity_ws := Vector3.ZERO
var yaw_rate := 0.0
var walking := false
var grounded := true

func _ready() -> void:
    rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
    if not ik.bind_clip(walk, 240, 0.002):
        push_warning("检查骨链、动画轨道与落地容差")

func _physics_process(dt: float) -> void:
    if walking:
        clock = fposmod(clock + dt * play_rate, walk.length)
    ik.gait.apply(rig, clock)
    ik.prepare(dt, clock, play_rate, velocity_ws, walking, grounded, yaw_rate)
    rig.advance(dt)
```

如果用 AnimationTree 或 AnimationPlayer 播放，保留它们提供的姿态，去掉 `ik.gait.apply`，把当前片段的时间传给 `prepare`。使用手动求值时，先推进动画，再调用 `prepare` 和一次 `rig.advance`。停步时让已开始的摆动继续播放直至落地。角色瞬移、换骨架或换片段后要清空锚点，使用 `reset_state()` 或重新 `bind_clip()`。默认落点偏移达到 1.2 cm 时重建缓存的路径。

## 接入转向和动态障碍

`MotionEnvelope3D` 是可选模块。使用单个循环的前进步态，角色面向 +Z，两个落地事件相隔半个周期。把动态横杆放在独立碰撞层，从静态地面查询掩码中排除。将下方初始化逻辑合入角色的 `_ready()`。

```gdscript
ik.terrain_mask = 1
ik.motion = MotionEnvelope3D.new()
```

移动控制器在同一物理帧内先更新角色和障碍，再提供横杆的 `CollisionShape3D`、世界速度和本次转向命令剩余秒数。每帧重新登记所有仍存在的活动横杆。示例调用顺序如下。

```gdscript
ik.motion.begin_frame(seconds_to_finish_turn)
ik.motion.track(gate_shape, gate_velocity_ws, 1.28)
ik.prepare(dt, clock, play_rate, velocity_ws, walking, grounded, yaw_rate)
rig.advance(dt)
```

- 没有已知的转向终点时，使用 `begin_frame()` 按当前角速度继续外推。横杆速度单位为米每秒，和角色速度使用同一时间尺度。角速度使用弧度每秒。
- 横杆使用 BoxShape3D。局部 X 沿导轨，Y 沿坡面法线，Z 沿穿越方向。第三个参数以米为单位，为支撑脚预留横向行程，示例中为 1.28 m。求解器每帧根据当前盒体位置和速度更新摆动净空。示例横杆在局部 X 方向平移或沿 Y 方向升降，底部不会升离坡面。
- 角色转角与坡道几何由测试控制器生成，修改器不读取未来路线、障碍时间表或测试用的期望值。实际接入顺序见 `predictive/lab.gd`。瞬移或更换动画后需要重置 IK。

## 复现和测试

在工程根目录执行以下命令。除最后三项外均可无窗口运行，图形输入测试需要可用的显示设备。

```bash
godot --headless --fixed-fps 60 --script res://tests/test_park.gd
godot --headless --fixed-fps 60 --script res://tests/test_running.gd
godot --headless --fixed-fps 60 --script res://tests/test_running.gd -- --extra
godot --headless --fixed-fps 60 --script res://tests/test_dynamic.gd -- --matrix
godot --headless --fixed-fps 60 --script res://tests/test_dynamic.gd -- --stop
godot --headless --fixed-fps 60 --script res://tests/test_turns.gd
godot --headless --fixed-fps 60 --script res://tests/test_predictive.gd
godot --headless --fixed-fps 60 --script res://tests/test_comparison.gd
godot --headless --script res://tests/test_ik.gd
godot --headless --fixed-fps 20 --script res://tests/test_demo.gd
godot --fixed-fps 60 --script res://tests/test_park_controls.gd
godot --fixed-fps 60 --script res://tests/test_controls.gd
godot --fixed-fps 60 --script res://tests/test_run_controls.gd
```

`predictive/author_walk.gd` 是独立的动画生成脚本，生成走路动画时不读取地形。工程已附带 `predictive/walk.tres`，通常不必重建。手动运行生成脚本会覆盖该文件。测试数值与使用条件见 [急转与动态障碍测试](DYNAMIC.md)、[弯道测试报告](TURNS.md) 和 [直线验证记录](VALIDATION.md)。

## 步行模块的适用范围

本次实现针对沿固定路线前进的双足角色。路线由控制器驱动，IK 通过碰撞查询决定高度，保留大部分原动画的水平落脚位置。控制器提供立足基准，算法不负责角色导航或自动寻找台阶中心。样例的步幅与踏板间距相配。已验证静态坡道和楼梯，以及倾斜弯道上的移动横杆。急转测试使用有限角速度和已知当前指令的剩余时长，未覆盖瞬间反向、移动平台、旋转障碍、跑跳和多动画混合。检测针对鞋底和静态支撑点。实际游戏还需用角色控制器处理全身碰撞、不可跨越的障碍和需要绕行的情况。


## 参考与字体

预测方法参考《UE5预测IK——从“做不出来”到“原来如此”——试错复盘个人心路历程》。工程使用 Godot 实现预测与骨骼求解。

白盒场内置 Noto Sans CJK SC 的字形子集，字体授权见 [SIL Open Font License 1.1](park/FONT-LICENSE.txt)。
