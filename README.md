<p align="center">
  <img src="docs/images/banner.png" alt="CineSub" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-black?logo=apple" alt="iOS 18+">
  <img src="https://img.shields.io/badge/SwiftUI-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License">
</p>

看电影没有中文字幕的时候，打开 CineSub，把手机放在旁边。手机听到台词，屏幕上就出字幕，上面中文，下面原文。

电视、电脑、电影院都能用，不挑片源，也不用找字幕文件。

<p align="center">
  <img src="docs/images/cinema.png" alt="影院模式" width="80%">
</p>

## 能做什么

### 翻译前先了解这部片子

选好电影，App 先去 TMDB 查简介和演员表，再让大模型整理出人物、译名、常见说法这些背景信息。翻每句台词的时候，背景信息、前面的剧情和最近二十几句对白都会一起发过去，所以同一个人名不会这句一个译法、下句又换一个，「他」「她」指的是谁也基本不会弄错。

这些信息也会给语音识别用，生僻的人名地名能听得更准。

### 知道是谁在说话

每个人的声音会被区分开，再根据前后文猜是哪个角色。字幕上会写名字，不同的人用不同颜色。

一个人的名字认出来以后，他前面说过的话也会补上名字。如果认错了，点一下名字，从演员表里选对的人就行，这个人前后的台词会一起改过来。

<p align="center">
  <img src="docs/images/speaker.png" alt="修改说话人" width="70%">
</p>

### 字幕跟得上

一句话说完，手机自带的翻译先给一个粗略的版本，颜色淡一点。大模型翻好了再换成正式的。台词再密也不会出现画面都过去了字幕还没出来的情况。

### 可以只看原文，也可以只用手机翻译

看的时候随时能换：

- **只看原文**：不翻译，听力够用的时候对着看
- **手机翻译**：用 iPhone 自带的翻译，不花钱，但人名、语气处理得一般
- **大模型翻译**：效果最好，也能认出说话人

换过去以后，最近几句会马上按新方式重新翻。

### 在电影院也能用

背景全黑，字幕颜色可以选琥珀、暗红、暗灰，屏幕亮度能调到最低，不晃旁边的人。字号、亮度、要不要原文，看的时候都能改。

字幕可以往上翻，看刚才没看清的台词，翻回最底下又会自动跟着走。锁屏也照样在听，锁屏和灵动岛上能看到最新一句。

<p align="center">
  <img src="docs/images/adjust.png" alt="调节面板" width="70%">
</p>

### 看过的都留着

每场都会自动保存，中途退出也不会丢。回看时按时间分好了段，也可以只看某一个人的台词，还能导出成 SRT 字幕文件。

<p align="center">
  <img src="docs/images/history.png" alt="历史回看" width="80%">
</p>

### 支持哪些语言

- 原声：英语、日语、韩语、粤语、法语、德语、西班牙语、意大利语、葡萄牙语、俄语、泰语、越南语、印地语、印尼语、土耳其语、阿拉伯语、中文等，不确定的话可以让它自己判断
- 翻成：简体中文、繁体中文、英语、日语、韩语
- 界面目前只有简体中文

## 需要哪些服务

App 本身不收钱，但要用到下面几个服务，Key 需要自己去申请：

- [Soniox](https://soniox.com)：语音识别，需要充值
- [OpenRouter](https://openrouter.ai)：翻译用的大模型，默认是 DeepSeek，需要充值
- [TMDB](https://www.themoviedb.org)：查电影资料，免费，可以不填

只看原文或者只用手机翻译的话，用不到 OpenRouter。

## 安装

要一台 Mac（Xcode 16 以上）和一台 iPhone（iOS 18 以上）。模拟器能看界面，但没法收音。没有付费开发者账号也能装，只是每 7 天要重新装一次。

```bash
git clone https://github.com/GarrickZ2/CineSub.git
cd CineSub
brew install xcodegen
cp Config/Signing.example.xcconfig Config/Signing.xcconfig
```

打开 `Config/Signing.xcconfig`，改两行：

- `DEVELOPMENT_TEAM`：你的 Team ID，Xcode → Settings → Accounts 里能找到
- `BUNDLE_ID_PREFIX`：换成你自己的，比如 `com.yourname`

这个文件已经加进 `.gitignore`，不会被提交。

```bash
xcodegen generate
open CineSub.xcodeproj
```

手机连上电脑，在 Xcode 里选你的手机，点运行。第一次装好后，去手机「设置 → 通用 → VPN 与设备管理」里点一下信任。

## 第一次打开

会有一个引导：先选字幕翻成什么语言，然后一个一个填 Key，填完马上会检查能不能用。

<p align="center">
  <img src="docs/images/onboarding-language.png" alt="选择翻译语言" width="49%">
  <img src="docs/images/settings.png" alt="设置" width="49%">
</p>

1. Soniox：去 [console.soniox.com](https://console.soniox.com) 注册、充值，新建一个 API Key
2. OpenRouter：去 [openrouter.ai](https://openrouter.ai/settings/keys) 登录、充值，新建一个 Key
3. TMDB（可以跳过）：去 [themoviedb.org](https://www.themoviedb.org/settings/api) 申请，复制 API Read Access Token

Key 只存在手机的钥匙串里。

还没弄 Key 的话，可以先去「设置 → 预览影院模式」看看效果。

## 怎么用

1. 在首页搜电影，点进去，背景信息会自己生成，想补充也可以自己加
2. 点开始，手机放得离喇叭近一点
3. 电影暂停的时候也点一下暂停，这段时间不会计费，字幕时间也不会乱

几个小建议：

- 手机离声音越近越准，背景音乐太大或者几个人抢着说话的时候会差一些
- 人名认错了就点名字改
- 两三个小时下来挺费电的，最好插着充电
- 在电影院还嫌屏幕亮，可以打开 iOS 的「降低白点值」

## 数据去了哪里

这个 App 没有自己的服务器：

- 声音直接发给 Soniox 识别，手机上不存录音
- 识别出来的文字和电影资料发给 OpenRouter 翻译
- Key 存在钥匙串里，历史记录只在手机上

## 实现

```
麦克风（16 kHz PCM）
  → Soniox 实时识别：原文、说话人、语种、断句
  → Apple Translation：手机上先出一个粗译
  → DeepSeek（通过 OpenRouter）：带上下文的正式翻译
       每次都带：翻译规则 + 背景信息（这部分能命中缓存）
       剧情摘要：大约每 40 句更新一次，顺便补充术语
       最近 24 句：原文、译文、说话人
       说话人：声音标签和角色名对应，判断几次都一致才显示
  → 影院模式 / 锁屏实时活动 / 历史记录（可导出 SRT）
```

<details>
<summary>代码在哪</summary>

| 路径 | 内容 |
|---|---|
| `CineSub/Services/SessionController.swift` | 整个流程：断句、合并短句、断线重连、认说话人、锁屏实时活动、自动保存 |
| `CineSub/Services/ContextTranslator.swift` | 带上下文的翻译、剧情摘要 |
| `CineSub/Services/BriefGenerator.swift` | 生成背景信息 |
| `CineSub/Services/SonioxClient.swift` | 连接 Soniox |
| `CineSub/Services/AudioCapture.swift` | 录音、转采样率 |
| `CineSub/Views/CinemaView.swift` | 影院模式、调节面板、历史回看 |
| `CineSubWidget/` | 锁屏和灵动岛 |
| `CineSub/Resources/Localizable.xcstrings` | 界面文字 |
| `Config/` | 构建配置，自己的签名放在 `Signing.xcconfig` |

</details>

<details>
<summary>想把界面翻成别的语言</summary>

界面文字在 `CineSub/Resources/Localizable.xcstrings` 和 `CineSubWidget/Resources/Localizable.xcstrings` 里。用 Xcode 打开，加一种语言把翻译填上，再把语言代码加到 `CineSub/Models/Models.swift` 的 `AppLanguage.supported` 里就行。用命令行编译的话，跑一下 `scripts/sync-strings.sh` 把新加的文字同步进去。

</details>

## 目前的问题

- 要联网。大模型的翻译会晚一两秒，这中间先显示手机的粗译
- 角色多、声音又像的时候，说话人可能认混，需要手动改
- 用免费账号装的，7 天后要重装

## 用到的服务

- [Soniox](https://soniox.com)：语音识别
- [OpenRouter](https://openrouter.ai)、[DeepSeek](https://www.deepseek.com)：翻译
- [TMDB](https://www.themoviedb.org)：电影资料。This product uses the TMDB API but is not endorsed or certified by TMDB.
- Apple Translation：手机上的翻译

## License

[MIT](LICENSE)
