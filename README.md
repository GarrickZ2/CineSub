<p align="center">
  <img src="docs/images/banner.png" alt="CineSub：看任何电影，都有实时双语字幕" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-black?logo=apple" alt="iOS 18+">
  <img src="https://img.shields.io/badge/SwiftUI-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/成本-约%20¥3–5%20%2F%20部电影-d9a05b" alt="每部电影约 3–5 元">
  <img src="https://img.shields.io/badge/API%20Key-只存钥匙串-2f6f4f" alt="Key 只存钥匙串">
  <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License">
</p>

<p align="center">
  <b>电视上那部没字幕的日剧电影、出差酒店里的英文频道、影院里的原声场——<br>
  把 iPhone 放在身边，字幕就来了。</b>
</p>

---

**CineSub** 用 iPhone 的麦克风收听正在播放的对白，实时生成**原文 + 译文**的双语字幕。它不是逐句硬翻的机器：开场前，它会先读一遍这部电影——剧情、人物、译名、术语——再像一个看过前半部的观众那样，结合前文翻译每一句台词，还能认出**是谁在说话**。

不用找片源、不用下字幕文件、不依赖任何播放器。只要你听得见，它就能翻。

<p align="center">
  <img src="docs/images/cinema.png" alt="影院模式：按说话人上色的双语字幕" width="80%">
</p>

## ✨ 亮点

### 🎬 懂剧情的翻译，而不是逐句机翻
- 选好片子，CineSub 会从 TMDB 拉取简介和演员表，让大模型生成一张**影片背景卡**：人物译名、关系、术语、台词风格。
- 翻译每一句时都带着背景卡、**滚动更新的剧情摘要**和最近 24 句对白。人名前后统一，称呼和语气贴合人物，「He」到底指谁也不会搞错。
- 背景卡同时喂给语音识别，罕见人名和地名的识别也更准。

### 🗣️ 知道是谁在说话
- 声纹区分 + 大模型结合上下文推断角色，字幕上直接标出**「玛拉」「伊莱」**，每个人一种颜色。
- 认得不对？点一下名字，从演员表里选一个，**整段台词一起改正**，不耽误看片。
- 名字一旦认出，会自动回填到这个人之前说过的所有台词上。

<p align="center">
  <img src="docs/images/speaker.png" alt="点名字修正说话人" width="70%">
</p>

### ⚡ 快：先出初稿，再出精译
- 每句话一断开，iPhone **本机翻译**就先给出一版浅色初稿，几乎零延迟。
- 大模型的精译一到，原地替换成正式译文。台词再密，也不会「字幕还没出来，镜头已经切走了」。
- 碎句自动合并、批量请求、并发翻译，延迟和成本都压到最低。

### 🔀 三种翻译方式，看片时随时切换
| 方式 | 适合 | 费用 |
|---|---|---|
| **只看原文** | 听力够用，只想看看原文对一下 | 只有语音识别费 |
| **手机翻译** | 情节简单的片子，或者想零成本 | 翻译免费（iPhone 本机） |
| **大模型翻译** | 对白密、人物多、想看懂每一句 | 约 ¥1–2 / 部 |

切换后，最近几句会按新方式自动补翻。

### 🌙 为影院设计的暗色模式
- 纯黑背景，**暗琥珀 / 暗红 / 暗灰**三种字幕色，屏幕亮度可以压到 0%，不打扰身边的人。
- 字幕亮度、字号、是否显示原文、按说话人上色，都能边看边调。
- 列表可以上下滑动回看刚才的台词，停在底部时自动跟随最新一句，一键「回到最新」。
- **锁屏也继续听**，2～3 小时的长片没问题；锁屏和灵动岛上通过实时活动显示最新字幕。

<p align="center">
  <img src="docs/images/adjust.png" alt="亮度、颜色和翻译方式调节" width="70%">
</p>

### 📚 每一场都会存下来
- 看完自动保存，中途退出也不会丢。
- 历史回看和影院模式是同一种排版：时间分段、按人物筛选台词，一键**导出 SRT 字幕文件**。

<p align="center">
  <img src="docs/images/history.png" alt="历史回看：时间分段与人物筛选" width="80%">
</p>

### 🌍 支持的语言
- **影片原声**：自动识别，或指定英语、日语、韩语、粤语、法语、德语、西班牙语、意大利语、葡萄牙语、俄语、泰语、越南语、印地语、印尼语、土耳其语、阿拉伯语、中文等。
- **翻译成**：简体中文、繁體中文、English、日本語、한국어。
- 界面已经做好多语言架构，目前提供简体中文。

## 💰 用一次要多少钱？

CineSub 本身免费，用到的是按量付费的第三方服务，**Key 由你自己申请，钱直接付给服务商**：

| 服务 | 用途 | 一部 2 小时电影大约 |
|---|---|---|
| [Soniox](https://soniox.com) | 实时语音识别 + 说话人区分 | $0.24 |
| [OpenRouter](https://openrouter.ai)（默认 DeepSeek V4.1 Flash） | 结合上下文的翻译 | $0.05–0.25 |
| [TMDB](https://www.themoviedb.org) | 电影资料 | 免费 |
| Apple 本机翻译 | 快速初稿 / 手机翻译模式 | 免费 |

**合计一部电影大约 ¥2–4。** 只看原文或者用手机翻译时更便宜。各服务首充 $5–10 就能看很多部。

## 🚀 快速开始

### 1. 准备
- 一台 Mac，安装 Xcode 16 或更新版本
- 一台 iOS 18+ 的 iPhone（模拟器也能看界面，但没法收音）
- 一个 Apple ID（免费的就可以真机安装，但签名 7 天后要重新装一次）

### 2. 构建并安装

```bash
git clone https://github.com/GarrickZ2/CineSub.git
cd CineSub
brew install xcodegen          # 如果还没装
cp Config/Signing.example.xcconfig Config/Signing.xcconfig
```

打开 `Config/Signing.xcconfig`，填两项：
- `DEVELOPMENT_TEAM`：你的 Team ID（Xcode → Settings → Accounts 里能看到，免费的 Personal Team 也行）
- `BUNDLE_ID_PREFIX`：随便一个属于你的前缀，比如 `com.yourname`

```bash
xcodegen generate
open CineSub.xcodeproj
```

用数据线连上 iPhone，在 Xcode 里选中它，点 ▶︎ 运行。第一次运行需要在 iPhone 的 **设置 → 通用 → VPN 与设备管理** 里信任你的开发者证书。

> `Config/Signing.xcconfig` 已经在 `.gitignore` 里，你的 Team ID 不会被提交。

### 3. 申请 Key（大约 5 分钟）
第一次打开 App 会有引导：先选字幕要翻译成什么语言，再一步一步带你申请、粘贴并验证 Key。

<p align="center">
  <img src="docs/images/onboarding-language.png" alt="引导第一步：选择翻译语言" width="49%">
  <img src="docs/images/settings.png" alt="设置：Key、语言和翻译方式" width="49%">
</p>


1. **Soniox**：在 [console.soniox.com](https://console.soniox.com) 注册、充值，在 API Keys 里创建一个 Key
2. **OpenRouter**：在 [openrouter.ai](https://openrouter.ai/settings/keys) 登录、充值 Credits，创建一个 Key
3. **TMDB**（可选）：在 [themoviedb.org](https://www.themoviedb.org/settings/api) 免费申请，复制「API Read Access Token」

所有 Key 只保存在这台 iPhone 的**钥匙串**里，不会上传到除对应服务以外的任何地方。

### 4. 开始看片
1. 在首页搜索并选择电影，CineSub 会自动生成背景卡（也可以补充你自己找的资料）
2. 点「开始」，把手机放在离音箱近一点的地方
3. 享受电影 🍿

> 不想先申请 Key？在 **设置 → 预览影院模式（演示数据）** 里可以直接看效果。

## 💡 使用小贴士
- **离声源近一点**：手机放在电视音箱或电脑旁边，识别准确率会明显提升。
- **电影暂停就点暂停**：暂停时不上传音频、不计费，字幕时间轴也会对齐。
- **人名认错了**：点字幕上方的名字，从演员表里选对的人，整段一起改。
- **长片记得充电**：连续收音 + 网络请求，三小时会比较耗电。
- **在电影院**：屏幕亮度调到最低，再把字幕亮度压低一点。还嫌亮的话，打开 iOS 的「降低白点值」。

## 🔐 隐私
- **不经过任何我们的服务器**：CineSub 没有后端，App 直接连各服务商。
- **音频**只以流的形式发给 Soniox 做识别，不在本地保存录音。
- **文字**（识别出的台词、影片资料）发给 OpenRouter 上的模型翻译。
- **Key** 只存在 iOS 钥匙串里，**历史字幕**只存在本机。

## 🛠️ 工作原理

```
麦克风（16 kHz PCM）
  → Soniox 实时识别：原文、说话人、语种、断句
  → Apple 本机翻译：每句话的快速初稿
  → DeepSeek（经 OpenRouter）结合上下文精译
       固定开头：翻译规则 + 影片背景卡（命中缓存，更便宜）
       滚动记忆：每约 40 句更新一次剧情摘要，并补充术语表
       近期对白：最近 24 句原文、译文和说话人
       说话人：声纹标签 → 角色名投票，多次一致才显示
  → 影院模式字幕 / 锁屏实时活动 / 历史存档（可导出 SRT）
```

<details>
<summary><b>目录结构</b></summary>

| 路径 | 内容 |
|---|---|
| `CineSub/Services/SessionController.swift` | 会话编排：断句、碎句合并、重连、说话人轨道与投票、实时活动、自动保存 |
| `CineSub/Services/ContextTranslator.swift` | 带上下文的批量翻译、滚动剧情摘要 |
| `CineSub/Services/BriefGenerator.swift` | 影片背景卡生成 |
| `CineSub/Services/SonioxClient.swift` | Soniox WebSocket 实时识别 |
| `CineSub/Services/AudioCapture.swift` | 麦克风采集与重采样 |
| `CineSub/Views/CinemaView.swift` | 影院模式、调节面板、历史回看 |
| `CineSubWidget/` | 锁屏和灵动岛实时活动 |
| `CineSub/Resources/Localizable.xcstrings` | 界面文案（多语言） |
| `Config/` | 构建配置；个人签名放在 `Signing.xcconfig`（不提交） |

</details>

<details>
<summary><b>想帮忙翻译界面？</b></summary>

界面文案都在 `CineSub/Resources/Localizable.xcstrings` 和 `CineSubWidget/Resources/Localizable.xcstrings`。在 Xcode 里打开它们、加一种语言、补齐翻译，再把语言代码加进 `CineSub/Models/Models.swift` 里的 `AppLanguage.supported`，就能启用。命令行构建后，可以用 `scripts/sync-strings.sh` 把新文案同步进字符串目录。

</details>

## ⚠️ 已知限制
- 需要联网；大模型翻译比画面慢 1～2 秒，本机初稿会先顶上。
- 几十个角色的群戏里，说话人区分可能把声音相近的人混在一起，可以随时点名字纠正。
- 背景音乐很响、多人同时说话时，识别会变差。
- 用免费 Apple ID 签名的安装包 7 天后失效，需要重新从 Xcode 安装一次。

## 🙏 致谢
- [Soniox](https://soniox.com)：实时语音识别与说话人区分
- [OpenRouter](https://openrouter.ai) 与 [DeepSeek](https://www.deepseek.com)：翻译模型
- [TMDB](https://www.themoviedb.org)：电影资料。*This product uses the TMDB API but is not endorsed or certified by TMDB.*
- Apple Translation：本机翻译

## 📄 License

[MIT](LICENSE) © 2026 Garrick Zhang

---

<p align="center">如果 CineSub 帮你看懂了一部电影，欢迎点一个 ⭐️</p>
