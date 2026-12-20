# voice-tools

本地语音朗读工具集：把开源 TTS 模型 **Qwen3-TTS** 跑在自己显卡上，通过 OpenAI 兼容 API 接入浏览器 [Read Aloud](https://github.com/ken107/read-aloud) 扩展，替代 Edge/Chrome 自带的"大声朗读"，中文朗读自然度显著更好。**全程本地推理，文字不出本机，无任何云服务依赖。**

实测性能（RTX 3080 Ti，Vulkan）：生成速度 RTFx 6.0–6.2（远超实时），首音延迟约 0.1 秒，短句端到端约 0.3 秒。

## 架构

```
浏览器 Read Aloud 扩展
        │  POST /v1/audio/speech (response_format=mp3，扩展硬编码)
        ▼
tts_proxy.py (端口 18766)          ← 本仓库的格式适配代理
        │  仅改写请求参数 mp3→wav，不碰音频数据
        ▼
speech.exe serve (端口 18765)      ← speech.cpp，OpenAI 兼容 TTS 服务
        │  Vulkan / GPU 推理，流式合成
        ▼
Qwen3-TTS 1.7B (Q8_0 GGUF, 2.29 GB)
```

需要代理的原因：Read Aloud 扩展把 `response_format` 硬编码为 `mp3`（源码 `js/tts-engines.js`，不可配置），而 speech.cpp 只接受 `wav`/`pcm`。代理只改写请求 JSON 里的这一个字段，音频原样透传，无转码、开销约 1–3 毫秒。

## 文件清单

| 文件 | 作用 |
|---|---|
| `start-tts.bat` | **双击启动**：自动检查依赖 → 清理旧进程 → 启动 TTS 服务和代理 → 健康检查 |
| `stop-tts.bat` | **双击停止**两个服务 |
| `tts_proxy.py` | 格式适配代理（Python 标准库，无第三方依赖；`--port` / `--upstream` 可调） |
| `read-aloud-voice-list.json` | Read Aloud 扩展里 Voice List 的配置示例（5 个中文音色） |
| `.gitignore` | 排除本地运行时（`speech.cpp/`）和测试产物（`session/`、`*.wav`） |

目录布局：speech.cpp 的运行时（`speech.exe` + 模型缓存说明见下文）放在仓库同级子目录 `speech.cpp\`；`session\` 存放测试产物，两者都不入库。

## 一、依赖清单

### 1. speech.cpp（TTS 推理引擎）

- **版本**：0.20.0（或 ≥ 0.8.4，0.8.4 修复了 Vulkan 上 Q5_K/Q4_K 的 NaN 问题）
- **平台包**：`speech-<版本>-windows-x64-vulkan.zip`（N 卡走 Vulkan 驱动，无需装 CUDA 工具链）
- **官方安装**（PowerShell，需能访问 GitHub）：

  ```powershell
  irm https://raw.githubusercontent.com/nyosegawa/speech.cpp/main/install.ps1 | iex
  ```

- **国内网络**：GitHub 直连不通时，从 https://gh-proxy.com 镜像下载 release zip，解压到本仓库旁的 `speech.cpp\` 目录（即保证 `speech.exe` 位于 `<仓库目录>\speech.cpp\speech.exe`，`start-tts.bat` 默认按这个位置找，也可改 bat 顶部的 `SPEECH_HOME`）
- **硬件要求**：支持 Vulkan 的显卡；1.7B Q8_0 运行时显存约 2.4 GB，4 GB 显存以上即可
- 项目主页：https://github.com/nyosegawa/speech.cpp

### 2. 模型文件（首次运行前手动下载，或让 speech.exe 自动下载）

| 项 | 值 |
|---|---|
| 模型 | Qwen3-TTS-12Hz-1.7B-CustomVoice，量化 **Q8_0** |
| 大小 | 2,287,780,352 字节（2.29 GB） |
| SHA256 | `1bc0ef69547c003507b6536639a6080c8856382f4d0963b15d4475528330592d` |
| HF 仓库 | `sakasegawa/Qwen3-TTS-12Hz-1.7B-CustomVoice-GGUF`，revision `a72e6c6575d67652488cdffc1c863215a9899978` |
| 上游模型 | https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice （Apache-2.0） |
| 存放路径 | `%LOCALAPPDATA%\speech.cpp\models\sakasegawa--Qwen3-TTS-12Hz-1.7B-CustomVoice-GGUF\1bc0ef69547c003507b6536639a6080c8856382f4d0963b15d4475528330592d\Qwen3-TTS-12Hz-1.7B-CustomVoice-Q8_0.gguf` |

- **自动下载**：直接跑 `speech tts qwen3-tts-1.7b "test"`，会自动从 HuggingFace 拉取（国内需代理）
- **手动下载**（国内推荐）：用 https://hf-mirror.com 镜像，把 URL 里的 `huggingface.co` 换成 `hf-mirror.com` 后下载上面的 GGUF，放到上表路径（目录需自己创建）。**该路径是 speech.cpp 按 SHA256 命名的缓存目录，改了会识别不到**

  ```powershell
  curl.exe -L --fail -C - --retry 20 --retry-all-errors -o <存放路径>\Qwen3-TTS-12Hz-1.7B-CustomVoice-Q8_0.gguf `
    "https://hf-mirror.com/sakasegawa/Qwen3-TTS-12Hz-1.7B-CustomVoice-GGUF/resolve/a72e6c6575d67652488cdffc1c863215a9899978/Qwen3-TTS-12Hz-1.7B-CustomVoice-Q8_0.gguf"
  ```

- 模型能力：10 种语言（含中文），1.7B 支持自然语言指令控制语气（`--instructions`）；本包 9 个预置音色中 5 个是中文（见下文音色表）
- 更小显存可换 `qwen3-tts-0.6b`（0.88–1.21 GB），或 1.7B 的 Q4_K（1.33 GB，改 bat 里的 `MODEL=qwen3-tts-1.7b:q4_k`）

### 3. Python（仅代理需要）

- Python 3.8+，**无任何第三方库**（纯标准库）
- 已装 Python 的机器不用做任何事

### 4. Read Aloud 浏览器扩展

- **Edge 商店**：https://microsoftedge.microsoft.com/addons/detail/read-aloud-a-text-to-spe/pnfonnnmfjnpfgagnklfaccicnnjcdkm （v2.22，扩展 ID `pnfonnnmfjnpfgagnklfaccicnnjcdkm`）
- **Chrome 商店**：https://chromewebstore.google.com/detail/hdhinadidafjejdhmfkjgnolgimiaplp （v2.30，注意：两个商店的扩展 ID 不同，CORS 白名单要对应改，见"排错"第 1 条）
- 自定义端点功能需扩展版本 ≥ 2.19

## 二、启动与使用

1. **双击 `start-tts.bat`**——它会检查依赖、清理残留进程、拉起两个服务窗口并做健康检查。两个黑色控制台窗口需保持开着（最小化即可）
2. 浏览器里配置 Read Aloud 扩展（只需一次）：
   - 右键扩展图标 → **选项（Options）** → Voices 下拉拉到最底 → **Enable custom voices**
   - **API URL**：`http://127.0.0.1:18766/v1`
   - **API Key**：留空
   - **Voice List**：粘贴 `read-aloud-voice-list.json` 的内容，Save
   - 扩展弹窗里语音选 **"OpenAI serena"** 等即可朗读
3. **双击 `stop-tts.bat`** 停止服务
4. 命令行直接生成音频（可选）：`"<仓库目录>\speech.cpp\speech.exe" tts qwen3-tts-1.7b --voice serena --language zh -o out.wav "要读的文字"`

### 中文音色

| 音色 | 描述 |
|---|---|
| serena | 温柔年轻女声（默认推荐） |
| vivian | 明亮偏锐女声 |
| dylan | 北京口音男声 |
| eric | 成都口音男声 |
| uncle_fu | 低沉大叔男声 |

另有英文 aiden / ryan，日语 ono_anna，韩语 sohee。

## 三、排错

| 现象 | 原因与解决 |
|---|---|
| 扩展里 "Failed to fetch" | speech.cpp 默认拒绝浏览器扩展的跨域请求。确认启动命令带 `--cors-origin chrome-extension://pnfonnnmfjnpfgagnklfaccicnnjcdkm`（`start-tts.bat` 已内置）。**Chrome 商店版扩展 ID 不同**，需把 bat 里的 `CORS_ORIGIN` 改为 `chrome-extension://hdhinadidafjejdhmfkjgnolgimiaplp` |
| 报 `response_format "mp3" is not supported` | 请求没走代理，直连了 18765。扩展 API URL 必须填 **18766**（代理端口） |
| 502 upstream unreachable | TTS 服务没起来，看 TTS server 窗口的报错；常见是模型文件不在缓存路径 |
| 首次播放卡 1–2 秒 | 服务刚启动时加载模型 + GPU 着色器编译，一次性开销，之后的请求正常 |
| 朗读中偶有卡顿 | 同卡跑了大 LLM 推理争抢资源；1.7B 只占 2.4 GB 显存，错峰使用即可 |
| 模型校验失败/加载不到 | 核对文件 SHA256 与存放路径（见依赖清单第 2 节），目录名就是文件 SHA256 |

## 四、端口与自定义

| 端口 | 服务 | 改法 |
|---|---|---|
| 18765 | speech.cpp（TTS 服务） | 改 `start-tts.bat` 里的 `SPEECH_PORT`，代理的 `--upstream` 同步改 |
| 18766 | 格式适配代理（扩展连这个） | 改 bat 里的 `PROXY_PORT`，扩展 API URL 同步改 |

> 端口特意选了 18765/18766 这种冷门号段，避开 8080/8090 等常用端口；如需再改，同步更新 `start-tts.bat`、`stop-tts.bat`、`tts_proxy.py` 默认值和扩展里的 API URL。

## 五、许可

- speech.cpp：Apache-2.0（项目见其仓库）
- Qwen3-TTS：Apache-2.0（阿里 Qwen 团队）
- 本仓库脚本：按你的需要自用/修改即可
