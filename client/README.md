[English](README.en.md)

# 魔女之旅 · 骑帚旅行（客户端版）

![伊蕾娜侧坐在扫帚上，贴着一片红蓝相间的花海低飞，前方是被午后阳光照亮的林子边缘，天上飘着白云。](docs/images/flower-sea.webp)

《魔女之旅 · 骑帚旅行》的 macOS、Windows 和网页版本都由这个 Godot 4 工程导出，使用同一份扩写后的前三话、世界、动作、战斗和配乐。[公开试玩站](https://weikezhang.cn/majo-no-tabitabi/)单独发布更新。

本项目是爱好者制作的非官方、非营利同人游戏，与原作权利方没有关系。

**客户端 0.2.0** 支持后台更新。旧版玩家请从[体验入口](https://weikezhang.cn/majo-no-tabitabi/)重新下载一次，完整解压后运行最外层的 `majo-client.exe` 或 `Majo.app`。以后打开同一个入口即可继续更新，已有进度保留。可在设置中关闭自动更新。Windows 应用未签名，Mac 应用仅本地签名，未经 Apple 公证。详见[发布说明](../tools/updater/README.md)。

## 画面：同一种画风，用本机的光来画

![密林里的一条林间小道：高大幽暗的树干之间，伊蕾娜坐在扫帚上悬停，头顶是密不透光的绿色树冠，脚边开着野花。](docs/images/deep-wood.webp)

桌面和网页共用柔和的明暗色阶、墨线轮廓、边缘光和 AgX 调色。桌面端的 Forward+ 渲染器还提供以下效果。

- **远距离阴影。** 高画质下级联阴影延伸到 260 米，最高画质下延伸到 360 米。
- **环境光遮蔽。** 草根、墙角和屋檐下都有接触阴影，房子和树稳稳地落在地上。
- **真正的体积雾**，光会在雾里散开。
- **按屏幕原生分辨率渲染**，加 4 倍多重采样抗锯齿。
- **最高画质**再加上 SDFGI 全局光照和 SSIL 间接光，适合独立显卡。

天空、天气、星痕湖的日食和水面共用一套模拟。桌面版在 Apple M5 上以 1080p 渲染测试场景，低、中、高三档每帧分别耗时 10、16.7 和 28.3 毫秒。

![伊蕾娜骑扫帚飞向魔法使之国：砂岩色的塔楼和红色尖顶从一圈白雾里升起，后面是群山。](docs/images/city-approach.webp)

## 故事：三话，然后接着写

### 第一话　见习魔女伊蕾娜

从故乡的书桌出发，到森林小屋向芙兰拜师。帮芙兰干活时学会第一个魔法，在和她的比试里学会战斗，然后是授名、胸针，和母亲道别。

![故乡的清晨：伊蕾娜骑扫帚飞过一片红瓦和蓝瓦的木筋房屋，远处是绿色的山丘。](docs/images/hometown.webp)

### 第二话　魔法使之国

这一话在客户端里是完整版。向西渡过星痕湖，遇上一场日食；穿过旷野和高山口，从城门飞进魔法使之国。守门人的欢迎、屋顶上的一次相撞和修屋瓦、被高级旅馆拒之门外、从屋顶天窗住进便宜的旅馆、胸针丢了之后在夜里的屋顶上搜寻，都能亲手玩到。之后在草地上教沙耶骑扫帚，练穿环、急停和放手后把扫帚唤回来，再去市场打听线索，直到胸针回来，清晨启程。

![伊蕾娜飞过魔法使之国密密层层的橙色屋顶，旁边是城堡的塔楼和一座钟楼，天上还有别的魔女骑着扫帚飞过。](docs/images/city-rooftops.webp)

![日全食下，伊蕾娜骑着扫帚掠过幽暗的星痕湖，黑色的太阳镶着一圈光，湖面闪着碎光。](docs/images/eclipse.webp)

### 第三话　如花般的少女

飞进一片看不见天空的密林，在树冠下面穿行，帽子还会被低处的树枝勾住。出了林子，眼前是一片没有人种过的花海，从扫帚上往下看，红、蓝、黄一道一道铺开。花海旁边，山顶上是一个小国塔冠之国。半年以后，路边书摊上的一份报纸为这段旅程收尾。片尾之后，整张地图可以自由旅行。

![从空中看，伊蕾娜飞向一座绿色山脊上的小城：城墙围着红瓦屋顶，山下是海。](docs/images/crown.webp)

### 扩写：前三话加到五小时以上

前三话的扩写已经做完，一共 39 个场景。第一话加了在芙兰小屋里的一年：家务、草原上的考验、四季和守夜星。第二话在魔法使之国里加了 18 个场景，从山口的风、屋顶上的城、跟着我飞，到真假宝石和模拟考试。第三话加了 12 个场景，有无天之林、关卡、火盆与城墙的灯、灰色的花海，一直到半年后。新内容都靠玩法来讲：在推理板上把线索排对，跟着别人飞或者领着别人走，用风吹动要拿捏力道的道具，按日历过日子。花海、密林和城镇的变化尽量让玩家亲手看到，不靠刷素材、硬等或者来回跑腿凑时长。

按数据估算，三话主线的正常首玩大约 5.7 小时（快的 3.9 小时，慢的 8.3 小时）。这个数最后要由真人第一次玩、不挂机的分章计时来核对，自动走通只算路线验收。每个场景的内容和预算见 [docs/story/EXPANSION.md](docs/story/EXPANSION.md)。

## 玩法

![跟在伊蕾娜身后，她沿着魔法使之国一条挂着路灯的街道走向集市的摊位和大教堂的台阶，魔女袍上是分明的卡通明暗。](docs/images/city-street.webp)

玩法和网页版一致：骑扫帚飞、攀爬、游泳，六种元素的魔法和它们之间的组合，看得见起手的斗法，六处残页试炼，牵星线和溯光，原野上的地标、迷星和机关，路边旅人的委托，魔法使之国的城市生活，换装和原创配乐。完整介绍和操作表见网页版的 [README](https://github.com/shoal-rat/majo-no-tabitabi#readme)。键位可以在设置里改。[网页版](docs/systems/web.md)使用 WebGL 2，支持横屏触控。

![跟拍镜头：伊蕾娜骑扫帚贴着花海低飞，朝林子飞去。](docs/images/broom-flowers.webp)

## 从源码运行

需要 [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)（版本钉在 `tools/ci/godot.lock`）、Node.js 22 和 Chrome。游戏的数据、素材和烘焙好的世界不进仓库，而是从网页版的一个固定提交（`tools/ci/web.lock`）生成：

```sh
git clone -b godot-client https://github.com/shoal-rat/majo-no-tabitabi.git majo-client
git clone https://github.com/shoal-rat/majo-no-tabitabi.git majo-web
git -C majo-web checkout "$(sed -n 's/^sha=//p' majo-client/tools/ci/web.lock)"
(cd majo-web && npm ci)
cd majo-client
MAJO_WEB=../majo-web tools/ci/prepare.sh
```

之后用 Godot 4.7.2 打开 `majo-client` 即可。跑无头测试：

```sh
GODOT=/path/to/godot tools/test.sh
```

## 构建网页版

准备好数据并安装同版本的单线程 Web 导出模板后，在客户端目录运行以下命令。测试、缓存和发布顺序见[网页版构建说明](docs/systems/web.md)。

```sh
tools/ci/map-bake.sh
python3 tools/web/build.py --web ../majo-web --out builds/web
python3 -m http.server 8751 --bind 127.0.0.1 --directory builds/web
```

## 开发文档

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)：客户端的结构
- [docs/PLAN.md](docs/PLAN.md)：各轮的计划和遗留问题
- [docs/systems/](docs/systems/)：每个系统一份说明，画面见 [look.md](docs/systems/look.md)，CI 和候选包见 [ci.md](docs/systems/ci.md)
- [docs/story/](docs/story/)：三话的时长基线和扩写计划

问题和建议请到置顶的 **[问题反馈专帖 #7](https://github.com/shoal-rat/majo-no-tabitabi/issues/7)**，注明是客户端版。
