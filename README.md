<p align="center">
  <img src="docs/images/banner.png" alt="CineSub" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-black?logo=apple" alt="iOS 18+">
  <img src="https://img.shields.io/badge/SwiftUI-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License">
</p>

用手机麦克风收音，给正在看的电影实时加双语字幕。电视、电脑、电影院都能用。

<p align="center">
  <img src="docs/images/cinema.png" alt="影院模式" width="80%">
</p>

## 功能

- 实时识别 + 翻译，译文在上、原文在下
- 开始前根据 TMDB 的简介和演员表生成背景信息（人物、译名、术语），翻译时带上剧情摘要和最近的对白，人名译法前后一致
- 区分说话人并标出角色名，认错了可以点名字从演员表里选
- 先显示 iPhone 本机翻译的初稿，大模型译完再替换
- 三种模式随时切换：只看原文 / 手机翻译 / 大模型翻译
- 黑底暗色字幕，可调屏幕亮度、字幕亮度、字号、颜色
- 字幕可以上下滑动回看
- 锁屏后继续收音，锁屏和灵动岛显示最新字幕
- 自动保存历史记录，可按人物筛选，可导出 SRT

<p align="center">
  <img src="docs/images/speaker.png" alt="修改说话人" width="49%">
  <img src="docs/images/adjust.png" alt="调节面板" width="49%">
</p>

<p align="center">
  <img src="docs/images/history.png" alt="历史记录" width="80%">
</p>

原声支持英语、日语、韩语、粤语、法语、德语、西班牙语等十几种，也可以自动识别。字幕可以翻成简体中文、繁体中文、英语、日语、韩语。

## 依赖的服务

需要自己申请 Key，填在 App 里，只存在本机钥匙串：

| 服务 | 用途 | 必需 |
|---|---|---|
| [Soniox](https://soniox.com) | 语音识别 | 是 |
| [OpenRouter](https://openrouter.ai) | 大模型翻译，默认 DeepSeek | 只在大模型翻译模式下需要 |
| [TMDB](https://www.themoviedb.org) | 电影资料 | 否 |

App 没有后端，音频直接发给 Soniox，文字直接发给 OpenRouter，不存录音。

## 编译

需要 Xcode 16+、iOS 18+ 真机（模拟器不能收音）。

```bash
git clone https://github.com/GarrickZ2/CineSub.git
cd CineSub
brew install xcodegen
cp Config/Signing.example.xcconfig Config/Signing.xcconfig
# 在 Signing.xcconfig 里填 DEVELOPMENT_TEAM 和 BUNDLE_ID_PREFIX
xcodegen generate
open CineSub.xcodeproj
```

免费 Apple ID 也能装，7 天后需要重装。首次安装后要在 设置 → 通用 → VPN 与设备管理 里信任证书。

首次打开有引导，按提示填 Key 即可。没有 Key 可以在 设置 → 预览影院模式 看演示。

<p align="center">
  <img src="docs/images/onboarding-language.png" alt="引导" width="49%">
  <img src="docs/images/settings.png" alt="设置" width="49%">
</p>

## 使用建议

- 手机尽量靠近音箱
- 电影暂停时在 App 里也暂停，不计费，时间轴也不会错位
- 长片建议边充电边用
- 影院里嫌亮可以再开 iOS 的「降低白点值」

## 实现

```
麦克风 16 kHz PCM
  → Soniox 流式识别（原文、说话人、语种、断句）
  → Apple Translation 本机初稿
  → DeepSeek via OpenRouter 上下文翻译
      规则 + 背景信息（固定前缀，可命中缓存）
      剧情摘要（约每 40 句更新）
      最近 24 句对白
      说话人标签 → 角色名投票
  → 字幕 / Live Activity / 历史记录
```

主要代码：

- `CineSub/Services/SessionController.swift`：会话流程、断句、说话人、自动保存
- `CineSub/Services/ContextTranslator.swift`：上下文翻译、剧情摘要
- `CineSub/Services/BriefGenerator.swift`：背景信息
- `CineSub/Services/SonioxClient.swift`：Soniox WebSocket
- `CineSub/Views/CinemaView.swift`：影院模式、历史回看
- `CineSubWidget/`：Live Activity

界面文案在 `Localizable.xcstrings`，目前只有简体中文。

## 已知问题

- 必须联网，大模型译文会晚 1～2 秒
- 角色多、声音接近时说话人可能认错
- 背景音乐大或多人同时说话时识别会变差

## 致谢

[Soniox](https://soniox.com) · [OpenRouter](https://openrouter.ai) · [DeepSeek](https://www.deepseek.com) · [TMDB](https://www.themoviedb.org)

This product uses the TMDB API but is not endorsed or certified by TMDB.

## License

[MIT](LICENSE)
