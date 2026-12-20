# Haru-4B 全双工语音对话 · 部署指南

本指南是 voice-tools 仓库「组件二：Haru-4B 全双工语音对话」的详细部署文档。日常使用只需 `start-tts.bat`（服务模式）或 `talk-haru.bat`（麦克风实时对话）；本文覆盖从零部署、模型下载、量化选型和排错。

## 一、Haru-4B 是什么

日本团队 **higurashi-ai** 于 2026-11 发布的开源（Apache-2.0）全双工语音对话基础模型，基于 Qwen3.5-4B 文本骨干 + 微软 VibeVoice 音频编解码器（MIT），总参约 5.3B。

- **原生全双工**：每 133ms 一帧，同时听你说话并生成自己的语音和文字，支持插话、被打断后恢复、附和（"嗯""对"）、笑声等，像打电话一样自然
- **9 种语言**：中文、英语、日语、韩语、德语、法语、西班牙语、葡萄牙语、俄语
- **音色克隆**：提供 3 秒–3 分钟干净单人录音即可指定音色；角色性格由文本「角色卡」控制
- **延迟**：MacBook M1 Max 端到端约 65ms；硬性要求是单帧推理 < 133ms 才能跟上对话节奏

> ⚠️ **重要限制**：它是预训练研究基座，**不是通用助手**——不是可靠的事实来源、不擅长遵循指令，可能答非所问、换语言、重复或沉默。适合语音交互体验、对话行为研究与二次微调。

## 二、模型文件信息

| 项 | 值 |
|---|---|
| 模型 | Haru-4B，量化 **Q6_K** |
| 大小 | 5,605,707,520 字节（5.61 GB） |
| SHA256 | `8db05e86acca046bc183d4e30fbda22ac775ba4767ae5a10bcd0d48f8d7db793` |
| HF 仓库 | `sakasegawa/Haru-4B-GGUF`，revision `fc026182f7bbfaa0400b2d44358a5e9e327b957f` |
| 上游模型 | https://huggingface.co/higurashi-ai/Haru-4B （Apache-2.0） |
| 存放路径 | `%LOCALAPPDATA%\speech.cpp\models\sakasegawa--Haru-4B-GGUF\8db05e86acca046bc183d4e30fbda22ac775ba4767ae5a10bcd0d48f8d7db793\Haru-4B-Q6_K.gguf` |

注意：这套 GGUF 是 speech.cpp 专有布局，**llama.cpp / LM Studio / Ollama 都跑不了**。

## 三、下载模型

### 自动下载

```sh
speech pull haru-4b:q6_k
```

首次会自动从 Hugging Face 拉取，支持断点续传（中断后重跑同一命令即可）。

### 国内网络 502 时的镜像替代方案（实测有效）

直连 huggingface.co 会持续 502，且 speech.cpp 不支持自定义下载源、`HF_ENDPOINT` 环境变量不生效。手动从镜像下载到它的缓存目录：

```powershell
# 1) 缓存目录名 = 模型文件 SHA-256（运行一次 pull 即可看到路径）
#    C:\Users\<你>\AppData\Local\speech.cpp\models\sakasegawa--Haru-4B-GGUF\8db05e86...\

# 2) 用镜像下载到该目录（支持断点续传 -C -）
curl.exe -L -C - --retry 8 --retry-delay 5 -o "Haru-4B-Q6_K.gguf.part" `
  "https://hf-mirror.com/sakasegawa/Haru-4B-GGUF/resolve/fc026182f7bbfaa0400b2d44358a5e9e327b957f/Haru-4B-Q6_K.gguf"

# 3) 校验 + 改名：SHA-256 应等于目录名；改名去掉 .part 后缀
Get-FileHash -Algorithm SHA256 Haru-4B-Q6_K.gguf.part
Rename-Item Haru-4B-Q6_K.gguf.part Haru-4B-Q6_K.gguf

# 4) 让官方校验确认
speech pull haru-4b:q6_k   # 输出 "is fetched already" 即成功
```

实测：hf-mirror 下载速度约 2.5 MB/s，5.61 GB 约 36 分钟。

## 四、运行方式（两种）

### 方式 A：服务模式（推荐，与 TTS 合并）

`start-tts.bat` 已经把 Haru 和 Qwen3-TTS 合并进**同一个 speech.exe serve 进程**：

```powershell
speech.exe serve qwen3-tts-1.7b haru-4b:q6_k --port 18765
```

- 浏览器打开 `http://127.0.0.1:18765/` → **Talk** 标签页即可语音对话（WebSocket `/v1/dialogue`）
- Read Aloud 朗读不受影响（`/v1/audio/speech` 照常工作）
- 显存/内存占用：Qwen3-TTS 约 2.4 GB + Haru Q6_K 约 5.6 GB ≈ 8 GB（12GB 显存的 RTX 3080 Ti 实测可同时跑）
- 只想要 TTS 时，把 `start-tts.bat` 里的 `HARU_MODEL` 清空即可

### 方式 B：独立实时对话

```powershell
talk-haru.bat
```

即 `speech talk haru-4b:q6_k --live`：麦克风进、扬声器出，独占一个进程。**务必戴耳机**，否则模型会通过麦克风听到自己的声音。注意：若服务模式也在跑 Haru，两个进程各自加载一份模型，内存翻倍——优先用服务模式的网页 Talk 页，或先 `stop-tts.bat`。

## 五、常用参数

| 参数 | 说明 |
|---|---|
| `--language zh` | 指定语言（zh/en/ja/ko/de/fr/es/pt/ru 或 auto） |
| `--persona "..."` | 角色人设（角色卡字段之一） |
| `--name` / `--gender` | 称呼与性别 |
| `--backchannel low\|mid\|high` | 插话附和的活跃程度 |
| `--speak-first` | 让模型先开口 |
| `--voice` / `--add-voice` | 指定/注册克隆音色（3 秒–3 分钟干净单人录音） |
| `--max-seconds` | 限制对话时长（显存紧张时调小） |
| `--top-k` / `--temperature` | 采样参数（默认 top_k=25, temp=0.7） |

## 六、量化档位选择（官方实测）

| 档位 | 文件大小 | 建议 |
|---|---|---|
| F16 | 10.56 GB | 音质最好，但 CPU 上太慢跑不动实时 |
| **Q8_0** | 6.62 GB | ⭐ CPU 场景首选，精度接近官方 |
| **Q6_K** | 5.61 GB | ⭐ GPU 场景推荐（本项目现用），速度余量大 |
| Q5_K | 5.05 GB | 已明显偏离官方精度，勉强可用 |
| Q4_K | 4.52 GB | ❌ 不建议，文本会断成标点和乱字符 |

判断标准只有一条：**单帧 < 133ms** 才能实时。8GB 显存单独跑 Q8_0 需把 `--max-seconds` 限制到 600 以内。

## 七、故障排查

| 现象 | 原因与处理 |
|---|---|
| 下载报 curl 502 | Hugging Face 被网络拦截，见第三节镜像方案 |
| 对话跟不上节奏 | 单帧 >133ms：换更小量化（q4_k）、确认走 GPU、或 `--max-seconds` 调小 |
| 模型自言自语/听到回声 | 没戴耳机，扬声器声音被麦克风回收 |
| 回复换语言/沉默/答非所问 | 模型本身特性（研究基座），用 `--language` 和角色卡约束 |
| 内存不足 | 只跑一个 Haru 进程（服务模式与 talk 模式二选一），或换 q4_k |
| 显存不够（与 TTS 同跑） | 把 `start-tts.bat` 的 `HARU_MODEL` 清空，TTS 与 Haru 分时使用 |

## 八、参考链接

- 官方仓库：<https://github.com/higurashi-ai/Haru>
- 官方模型卡：<https://huggingface.co/higurashi-ai/Haru-4B>
- GGUF（speech.cpp 专用）：<https://huggingface.co/sakasegawa/Haru-4B-GGUF>
- speech.cpp 文档：<https://github.com/nyosegawa/speech.cpp>
- 技术博客：<https://blog.higurashi.ai/melte/haru4b/>
