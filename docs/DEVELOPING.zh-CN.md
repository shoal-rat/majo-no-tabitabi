[← 回到游戏首页](../README.md) · [English](DEVELOPING.md)

# 运行、修改和发布

## 从源码运行和发布

桌面和网页共用 `client/`。先按[客户端说明](../client/README.md)准备数据，烘焙时使用 `client/tools/ci/web.lock` 指定的干净源码工作树。网页构建需要 Node.js 22.12 以上、Python 3.10 以上、Godot 4.7.2 及其 Web 导出模板。准备好[网页构建环境](../client/docs/systems/web.md)后，在仓库根目录运行以下命令。

```sh
npm ci
npm run release
npm run verify:web
npm run serve
```

用支持 WebGL 2 的浏览器打开[本机预览](http://127.0.0.1:8751/)。如果已有校验过的 `dist/`，只需运行最后一条。macOS 双击 `启动游戏.command` 会沿用 47327 端口。旧存档需要原来的浏览器、主机名和端口。

`npm run build` 和 `npm run release` 都会生成经过校验的 `dist/`。根目录供玩家选择版本，`play/` 是网页游戏。把整个目录部署到支持 HTTPS 的站点，可放在子目录下。[客户端发布流程](../tools/updater/README.md)会对同一提交导出的三个压缩包生成校验值，并签名版本清单。站点部署前会验证签名和 GitHub Release 文件，还会用 Windows 实包测试更新、存档和读档。

## 源码索引与验收脚本

游戏逻辑在 [client/](../client/)，网页加载和触控在 [client/tools/web/](../client/tools/web/)，版本选择页在 [site/](../site/)。[tools/client-web.mjs](../tools/client-web.mjs) 负责组装站点。以下索引指向旧版 JavaScript 数据源和烘焙工具，运行 `npm run serve:source` 可以查看这些输入。旧版 Electron 打包使用独立的 `release/electron-web/`。

| 想修改的内容 | 从这里开始 |
| --- | --- |
| 主线步骤和完成条件 | [src/story/questdefs.js](../src/story/questdefs.js) |
| 对白和任务说明 | [src/locales/zh-CN/story.dlg.main.js](../src/locales/zh-CN/story.dlg.main.js) · [story.quests.js](../src/locales/zh-CN/story.quests.js) |
| 芙兰的试炼和战斗教学 | [src/story/fran-spar.js](../src/story/fran-spar.js) · [spar-lessons.js](../src/story/spar-lessons.js) |
| 第一次用得上时的手记提醒 | [src/gameplay/onboarding.js](../src/gameplay/onboarding.js) |
| 路线、主路和剧情锚点 | [src/data/journey-map.js](../src/data/journey-map.js) |
| 分话登记（章节、国家、印章） | [src/data/episodes.js](../src/data/episodes.js) · [新增一话的步骤](api/ui.md#adding-an-episode) |
| 魔法使之国与城市生活 | [src/data/bellcrown.js](../src/data/bellcrown.js)（`CITY_LIFE`）· [src/world/builders/mage-city.js](../src/world/builders/mage-city.js) · [src/world/life/](../src/world/life/) |
| 地标、迷星、机关、飞行环线 | [src/data/landmarks.js](../src/data/landmarks.js) · [src/data/wilds.js](../src/data/wilds.js) · [src/gameplay/wilds.js](../src/gameplay/wilds.js) |
| 残页试炼 | [src/gameplay/wilds-pages.js](../src/gameplay/wilds-pages.js) · `src/data/wilds.js` 的 `PAGE_SITES` |
| 元素、组合与法术融合 | [src/elements/](../src/elements/) · [src/spells/fusions.js](../src/spells/fusions.js) |
| 魔物与战斗节奏 | [src/combat/](../src/combat/) · [src/combat/pacing.js](../src/combat/pacing.js) |
| 攀爬、游泳与气力 | [src/player/climb.js](../src/player/climb.js) · [src/player/stamina.js](../src/player/stamina.js) |
| 牵星线、结星、溯光 | [src/craft/](../src/craft/) · [src/data/craft.js](../src/data/craft.js)（能牵的部件、修复地点、数值）· [src/locales/zh-CN/craft.js](../src/locales/zh-CN/craft.js) |
| 地形破坏与恢复 | [src/world/destruction.js](../src/world/destruction.js) |
| 配乐 | [tools/music/](../tools/music/README.md) · 乐谱在 `cues/`，`node tools/music/render.mjs <曲名>` 渲染 |
| 雕出来的模型 | [tools/sculpt/](../tools/sculpt/README.md) · 用形状代码生成带 LOD 的 GLB。游戏地址加 `?sculpt=0` 看替换前的旧物件，`?sculpt=all` 打开全部，`?sculpt=类型,类型` 只开这几种 |
| 色调、太阳、天空、天气 | [src/render/post.js](../src/render/post.js)（`GRADES`、`LOOKS`）· [src/world/sky.js](../src/world/sky.js) · [src/world/journey-weather.js](../src/world/journey-weather.js) |
| 衣装 | [src/data/outfits.js](../src/data/outfits.js) · [src/ui/wardrobe.js](../src/ui/wardrobe.js) |
| 触屏操作 | [src/ui/touch.js](../src/ui/touch.js) |

新网站使用 `npm run verify:web` 和[浏览器端到端测试](../client/docs/systems/web.md)验收。以下脚本用一次性浏览器档案检查数据准备阶段的 JavaScript 源码。

```sh
node tools/acceptance/journey-story.mjs          # 标题页入口、三话主线到片尾名单、真实读档、芙兰试炼的两种结局、重温对练、第二话通关的旧档接上第三话
node tools/acceptance/journey-flight.mjs         # 横穿地图，检查天气、太阳、风车和读档后的弹坑
node tools/acceptance/journey-cloud-weather.mjs  # 沿天气锋面的云量变化，按存档时间重现
node tools/acceptance/journey-cloud-flight.mjs   # 骑扫帚钻进一朵白天的云，回头往下看，再降进云里
node tools/acceptance/journey-city-clouds.mjs    # 城墙被云遮住又重新出现，云隙光
node tools/acceptance/journey-eclipse.mjs        # 渡湖日食和水面倒影
node tools/acceptance/journey-activities.mjs     # 每类机关都用真实法术解开，拾迷星，飞一条环线，六处残页试炼，存档往返
node tools/acceptance/journey-errands.mjs        # 五个路边委托走完对话、飞行与施法，途中存档往返
node tools/acceptance/broom-wake.mjs             # 不开浏览器，检查扫帚的飞行受力和尾流
node tools/acceptance/meadow-wake.mjs            # 不开浏览器，检查花田里压出的草痕和卷起的花瓣
node tools/acceptance/pressure-waves.mjs         # 不开浏览器，检查水面的尾流和波纹
node tools/check-i18n.mjs src                    # 代码里没有写死玩家可见的文字
node tools/dead-code.mjs                         # 列出没被打包进游戏的源文件
```

`node tools/play.mjs --name x --script f.js [--mobile --size 844x390]` 可以无头运行旧版游戏、执行脚本、截图和模拟触屏。
