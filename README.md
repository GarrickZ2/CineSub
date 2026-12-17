<p align="center">
  <img src="docs/images/banner.png" alt="CineSub" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-black?logo=apple" alt="iOS 18+">
  <img src="https://img.shields.io/badge/SwiftUI-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License">
</p>

CineSub 是一个 iPhone App：用手机麦克风听电视、电脑或影院里放的电影，实时显示双语字幕，上面是译文，下面是原文。

我做它是因为经常碰到没有中文字幕的片子。片源不好找，字幕文件对不上，在电影院更没办法。现在把手机放在旁边就能看。

<p align="center">
  <img src="docs/images/cinema.png" alt="影院模式" width="80%">
</p>

## 功能

**结合剧情翻译**
选好电影后，App 会从 TMDB 拿到简介和演员表，让大模型先整理一份背景资料：人物译名、人物关系、专有名词和台词风格。之后每句台词翻译时都会带上这份资料、前面的剧情摘要和最近 24 句对白，所以人名前后一致，代词也不容易指错人。这份资料也会提供给语音识别，人名和地名识别得更准。

**区分说话人**
语音识别会区分不同的声音，大模型再根据上下文判断是哪个角色，字幕上会标出名字，每个人一种颜色。名字一旦确定，会回填到这个人之前的台词上。认错了就点一下名字，从演员表里选对的人，这个人的整段台词会一起改。

<p align="center">
  <img src="docs/images/speaker.png" alt="修改说话人" width="70%">
</p>

**先出机翻，再换成精译**
每句话说完，先用 iPhone 自带的翻译出一版初稿（颜色较浅），大模型的译文到了再替换掉。对白很密的时候也不会落下。短句会先攒着合并再发，减少请求次数。

**三种翻译方式**
看的时候可以随时切换：

| 方式 | 说明 | 费用 |
|---|---|---|
| 只看原文 | 只显示识别出的原文 | 只有语音识别 |
| 手机翻译 | iPhone 本机翻译，质量一般 | 翻译免费 |
| 大模型翻译 | 结合剧情翻译，能认出说话人 | 每部约 ¥1–2 |

切换后最近几句会按新方式重新翻译。

**暗色影院模式**
黑底，字幕有琥珀、暗红、暗灰三种颜色，屏幕亮度可以调到 0%。字幕亮度、字号、是否显示原文、是否按人上色都能边看边调。字幕可以往上翻看，停在最底下时自动跟随新台词。锁屏后会继续收听，锁屏界面和灵动岛上也能看到最新一句。

<p align="center">
  <img src="docs/images/adjust.png" alt="调节面板" width="70%">
</p>

**历史记录**
每场自动保存，中途退出也会保存。回看时按时间分段，可以只看某个人的台词，也可以导出 SRT 字幕文件。

<p align="center">
  <img src="docs/images/history.png" alt="历史回看" width="80%">
</p>

**语言**
- 原声：自动识别，也可以指定英语、日语、韩语、粤语、法语、德语、西班牙语、意大利语、葡萄牙语、俄语、泰语、越南语、印地语、印尼语、土耳其语、阿拉伯语、中文等
- 译成：简体中文、繁体中文、英语、日语、韩语
- 界面目前只有简体中文，已经支持多语言，欢迎补翻译

## 费用

App 免费，但需要自己申请几个服务的 Key，按用量付费：

| 服务 | 用途 | 一部 2 小时电影约 |
|---|---|---|
| [Soniox](https://soniox.com) | 实时语音识别、区分说话人 | $0.24 |
| [OpenRouter](https://openrouter.ai)（默认 DeepSeek V4.1 Flash） | 翻译 | $0.05–0.25 |
| [TMDB](https://www.themoviedb.org) | 电影资料 | 免费 |
| Apple 本机翻译 | 初稿、手机翻译模式 | 免费 |

加起来一部电影大概 ¥2–4，只看原文或用手机翻译会更便宜。Soniox 和 OpenRouter 各充 $5–10 能用很久。

## 安装

需要一台装了 Xcode 16 以上的 Mac，和一台 iOS 18 以上的 iPhone。模拟器能看界面，但收不了音。免费 Apple ID 也能装到真机，只是 7 天后要重新装一次。

```bash
git clone https://github.com/GarrickZ2/CineSub.git
cd CineSub
brew install xcodegen
cp Config/Signing.example.xcconfig Config/Signing.xcconfig
```

编辑 `Config/Signing.xcconfig`，填两项：
- `DEVELOPMENT_TEAM`：你的 Team ID，在 Xcode → Settings → Accounts 里能看到
- `BUNDLE_ID_PREFIX`：你自己的前缀，比如 `com.yourname`

这个文件不会被提交到 git。

```bash
xcodegen generate
open CineSub.xcodeproj
```

连上 iPhone，在 Xcode 里选中它，点运行。第一次装完要在手机的「设置 → 通用 → VPN 与设备管理」里信任开发者证书。

## 配置 Key

第一次打开会有引导：先选字幕要翻译成哪种语言，再逐个填 Key，每个都会当场验证。

<p align="center">
  <img src="docs/images/onboarding-language.png" alt="选择翻译语言" width="49%">
  <img src="docs/images/settings.png" alt="设置" width="49%">
</p>

1. Soniox：在 [console.soniox.com](https://console.soniox.com) 注册、充值，创建 API Key
2. OpenRouter：在 [openrouter.ai](https://openrouter.ai/settings/keys) 登录、充值，创建 Key
3. TMDB（可选）：在 [themoviedb.org](https://www.themoviedb.org/settings/api) 免费申请，复制 API Read Access Token

Key 只存在手机的钥匙串里。

没有 Key 也可以先在「设置 → 预览影院模式」里看演示效果。

## 使用

1. 首页搜索电影，进去后会自动生成背景资料，也可以自己补充
2. 点开始，手机尽量靠近音箱
3. 电影暂停时也点一下暂停，这段时间不计费，字幕时间也能对上

一些经验：
- 离声源越近，识别越准；背景音乐很响或多人同时说话时会差一些
- 人名认错了直接点名字改
- 长片会比较耗电，最好边充边看
- 在电影院里嫌屏幕亮，可以再打开 iOS 的「降低白点值」

## 隐私

App 没有自己的服务器，直接连各个服务：
- 音频以流的形式发给 Soniox 识别，本地不存录音
- 识别出的文字和电影资料发给 OpenRouter 上的模型翻译
- Key 存在钥匙串，历史记录只存在本机

## 实现

```
麦克风 16 kHz PCM
  → Soniox 实时识别：原文、说话人、语种、断句
  → Apple Translation：本机初稿
  → DeepSeek（经 OpenRouter）：带上下文翻译
       固定前缀：翻译规则 + 背景资料（可命中缓存）
       剧情摘要：大约每 40 句更新一次，顺带补充术语
       最近 24 句：原文、译文、说话人
       说话人：声纹标签对应角色名，多次判断一致才显示
  → 影院模式字幕 / 锁屏实时活动 / 历史记录（可导出 SRT）
```

<details>
<summary>目录结构</summary>

| 路径 | 内容 |
|---|---|
| `CineSub/Services/SessionController.swift` | 会话流程：断句、短句合并、重连、说话人判断、实时活动、自动保存 |
| `CineSub/Services/ContextTranslator.swift` | 带上下文的批量翻译和剧情摘要 |
| `CineSub/Services/BriefGenerator.swift` | 生成背景资料 |
| `CineSub/Services/SonioxClient.swift` | Soniox WebSocket |
| `CineSub/Services/AudioCapture.swift` | 麦克风采集和重采样 |
| `CineSub/Views/CinemaView.swift` | 影院模式、调节面板、历史回看 |
| `CineSubWidget/` | 锁屏和灵动岛实时活动 |
| `CineSub/Resources/Localizable.xcstrings` | 界面文案 |
| `Config/` | 构建配置，个人签名放在 `Signing.xcconfig` |

</details>

<details>
<summary>翻译界面</summary>

界面文案在 `CineSub/Resources/Localizable.xcstrings` 和 `CineSubWidget/Resources/Localizable.xcstrings`。在 Xcode 里加一种语言、补齐翻译，再把语言代码加到 `CineSub/Models/Models.swift` 的 `AppLanguage.supported` 里。用命令行构建的话，可以跑 `scripts/sync-strings.sh` 同步新文案。

</details>

## 已知问题

- 必须联网，大模型译文会比画面晚一两秒，期间显示本机初稿
- 角色很多、声音相近时，说话人可能会混，需要手动改
- 免费签名的安装包 7 天后失效

## 致谢

- [Soniox](https://soniox.com)：语音识别
- [OpenRouter](https://openrouter.ai)、[DeepSeek](https://www.deepseek.com)：翻译
- [TMDB](https://www.themoviedb.org)：电影资料。This product uses the TMDB API but is not endorsed or certified by TMDB.
- Apple Translation：本机翻译

## License

[MIT](LICENSE)
