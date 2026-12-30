**简体中文** · [English](./README.en.md)

# 被盗开源模型真是哈基米4 Carbon 吗？

**Gemini 4 Carbon 的部分代码确实被盗了，权重是否被盗仍未证实。** [谷歌公告](https://blog.google/innovation-and-ai/technology/safety-security/unauthorized-exfiltration-testing-environment/)和 [Alphabet 的 8-K 报告](https://www.sec.gov/Archives/edgar/data/1652044/000165204426000091/goog-20261224.htm)确认攻击者复制了代码，均未说明是否取得了模型权重。截至 2026 年 12 月 30 日，未见谷歌宣布开源 Gemini 4 Carbon 或公开发布其训练权重。即使有人泄露了真实权重，也不等于模型已经开源。

**这份上传内容极不可能是 Gemini 4 Carbon 训练完成后的完整权重。** 用 NumPy 的伪随机数生成器就能重建抽查分片的全部张量数据，连第 1 个分片里的词嵌入和注意力权重也能复现。加入原始文件头后，整文件的 SHA-256 校验值与 Hugging Face 公布的记录完全一致。

本次核验针对 2026 年 12 月 30 日查看的 [ryo19731101/Futago-4-Carbon 指定版本](https://huggingface.co/ryo19731101/Futago-4-Carbon/tree/6936f3f0a4910461f8d67004a26d8339d93ed8cd)。这次核验无法判断攻击者从谷歌拿走了什么。

> **安全建议**　别随便加载未知文件。本项目只提供核验代码、摘要记录和统计证明，不含模型权重。

## 复现结果与置信下限

| 检查 | 结果 | 能回答的问题 |
| --- | --- | --- |
| 定向核验 | 5 个分片全部匹配 | 社区报告的现象是否可复现，是否涉及关键层 |
| 随机核验 | 9 次抽取全部匹配 | 同一个生成规则在该版本中有多普遍 |
| 阴性对照 | 第 9 个分片换种子后不匹配 | 比对程序能否识别数据变化 |

**按文件个数计算，可复现分片比例的单侧 95% 置信下限为 238/331，即 71.9%（向下保留一位小数）。**

这个下限只用 9 次随机抽样的结果计算。238 是对该版本中可复现分片数量的统计下限，实际逐个核验的是上表中的两组样本。95% 描述抽样方法的覆盖率，不能用来估计模型造假的概率或文件的安全性。

**会不会只是部分专家从未参与训练？** 第 1 个分片还包含词嵌入、注意力和路由器权重。同一规则也能复现这些数据，因此仅靠部分专家未被使用，解释不了这个结果。

### 定向核验

| 分片编号 | 文件头标注的内容 | 随机种子 | SHA-256 比对 |
| ---: | --- | ---: | :---: |
| 1 | 词嵌入、注意力、路由器及专家权重 | 42 | 完全一致 |
| 9 | 第 1 层的专家权重 | 50 | 完全一致 |
| 10 | 第 1 层的专家权重 | 51 | 完全一致 |
| 11 | 第 1 层的专家权重 | 52 | 完全一致 |
| 331 | 第 42 层的专家权重 | 372 | 完全一致 |

第 9 个分片的文件头保持不变。种子为 `50` 时，校验值以 `70e5bc18` 开头，与仓库一致。改用 `51` 后，结果变为 `7a87fcef` 开头，与仓库不符。

### 随机核验

抽样前固定了[核验方案](evidence/protocol.json)。总体是[文件清单](https://huggingface.co/api/models/ryo19731101/Futago-4-Carbon/revision/6936f3f0a4910461f8d67004a26d8339d93ed8cd?blobs=true&securityStatus=true)中实际存在的 331 个分片。文件名中的 `00928` 表示计划分片数，未出现在这份清单里的文件不参与推断。

每次独立运行 `secrets.randbelow(331) + 1`，从编号 1 至 331 中等概率、有放回地抽取。事先约定抽 9 次，保留重复编号及与定向样本重合的编号。读取失败只重试原编号，仍无法核验则按失败计，不换样。

[实际抽取顺序](evidence/draws.json)为 `277 → 289 → 301 → 320 → 32 → 40 → 117 → 173 → 260`。9 次均按预先固定的规则匹配。抽样方案和时间来自本地记录，未做第三方时间戳认证。

<details>
<summary>展开查看 95% 置信下限的计算与 Lean 4 证明</summary>

设这个固定版本中有 $K$ 个分片能按同一规则匹配。独立、均匀、有放回抽样时，9 次全部匹配的概率为 $(K/331)^9$。这里只要求抽签相互独立，分片内容可以相关。

事先约定，若 9 次全部匹配，在 1 至 331 中取满足下式的最大整数作为下限 $L$。只要有一次未匹配，就报告保守下限 0。

$$
20(L-1)^9 \leq 331^9
$$

相邻两个整数满足 $20\cdot 237^9 \leq 331^9 < 20\cdot 238^9$。因此当真实可复现数至多为 237 时，9 次全中的概率不超过 5%。按同一方案反复取样，得到的下限不超过真实可复现数的比例至少为 95%。

[Confidence.lean](Confidence.lean) 使用 Lean 4.19.0 的标准库，对有序抽样序列计数。`Audit.coverage` 检查覆盖率，`Audit.sharp` 检查更高的全中下限为何不成立，`Audit.percentage` 检查百分比取值。运行命令为 `lean Confidence.lean`，详见[复核日志与公理清单](evidence/lean.txt)。

证明以所有有序抽样序列等可能、每个分片的匹配结果固定为前提。它没有验证操作系统的随机源、Python 实现、仓库元数据或谷歌失窃事件。

</details>

## 离线复现

本地环境配置有限，仅使用 CPython 3.13.2 和 NumPy 2.2.3。核验程序在内存中分块生成数据并计算哈希值。整个过程未下载或保存任何张量数据，也未将其加载到模型中。

在项目根目录运行以下命令。第一条只需 Python 标准库。后两条需要 NumPy，会在内存中分块生成数据，全量复算耗时较长。

```bash
# 检查抽样记录、重建文件头、核对文件大小，并从保存的结果重算置信下限
python verify.py

# 重算第 9 个分片及错误种子对照
python verify.py --shard 9

# 重算两轮抽样中的每个分片及阴性对照
python verify.py --all
```

[离线脚本](verify.py) 根据抽查到的张量名称、形状和排列顺序重建文件头。重建结果已与当时获取的文件头逐字节核对。脚本不联网，不导入仓库里的代码，也不写出权重。它使用[保存的校验值](evidence/results.csv)作为比对依据。如需独立核对来源，可对照下方提交对应的 [Hugging Face API 清单](https://huggingface.co/api/models/ryo19731101/Futago-4-Carbon/revision/6936f3f0a4910461f8d67004a26d8339d93ed8cd?blobs=true&securityStatus=true)中的 `lfs.sha256` 字段。

```text
6936f3f0a4910461f8d67004a26d8339d93ed8cd
```

<details>
<summary>展开查看原始核验流程与核心 Python 代码</summary>

1. **固定版本。** 记录每个目标分片的文件大小及 Git LFS 所列的大文件 SHA-256。另用 Git blob ID 核对 `README.md`、`config.json` 和 `.gitattributes`。
2. **仅读取文件头。** 按 [Safetensors 文档](https://huggingface.co/docs/safetensors/metadata_parsing)请求第 0 至 7 字节，将其按小端序无符号整数解释为头部长度，上限为 256 KiB。从偏移量 8 开始请求该长度的内容。核对 HTTP 206、返回范围和文件总大小，保留长度前缀及 JSON 填充字节。
3. **隔离检查。** 在临时 [Windows AppContainer](https://learn.microsoft.com/en-us/windows/win32/secauthz/implementing-an-appcontainer) 里运行审查程序，禁用网络和子进程。进程令牌显示能力数为零。系统拒绝了写入输入文件和读取隔离区外对照文件的请求。另行检查 JSON 重复键、FP8 类型、张量形状、偏移连续性和文件长度。上述离线命令本身不会创建 AppContainer。
4. **生成并比对。** 每个分片的种子为 `41 + 分片编号`，从头到尾使用同一个 PCG64 实例。每块最多 64 MiB，先生成幅值，再生成符号位。将完整文件头和生成的数据依次送入 SHA-256。参数 `payload_bytes` 取自最后一个张量的结束偏移量。

```python
import hashlib, numpy as np
def candidate(header, payload_bytes, seed):
    h = hashlib.sha256(header)
    rng = np.random.Generator(np.random.PCG64(seed))
    while payload_bytes:
        n = min(payload_bytes, 64 * 1024**2)
        mag = rng.integers(16, 48, size=n, dtype=np.uint8)
        sign = rng.integers(0, 2, size=n, dtype=np.uint8)
        h.update(mag | (sign << 7))
        payload_bytes -= n
    return h.hexdigest()
```

初次定向核验使用了 5 个文件头、3 个仓库文本文件和指定版本的文件清单，共 144,882 字节。补充随机核验另读取了 9 个文件头。两轮都没有下载权重数据区。

</details>

<details>
<summary>展开查看全部整文件 SHA-256 校验值</summary>

前 5 行为定向核验，接下来 9 行按随机抽取顺序排列，末行为第 9 个分片的错误种子对照。除末行外，所有结果均与指定版本的记录一致。

```text
分片  种子     文件字节数  本地重建文件的 SHA-256
   1    42  4,531,971,200  3581e77d967be177546490d20a43072eed81b3c91863144acd38549b164632c9
   9    50  3,221,237,672  70e5bc189e9d2fb7b723de7d5944a6e388ab4f0bf37bd1c652cc967d29badf40
  10    51  3,221,237,672  03858d30068a7627ef64e2a720423ad3e92fe71d31f028940499eca9747f1bd8
  11    52  3,221,237,752  e781703e091b47dfa20c6c015a2bf727ce5fc887fa903d3adef1c475ecdfeac7
 331   372  3,623,892,600  f6c13c391d3001f90cec62b7f3258babd0d05d1ca1e0719cc31951a9c5617817
 277   318  3,623,892,600  48d004a8ba04657ccf230074ab3375d7ae8c37410a7f0bbbf79869539f943d37
 289   330  3,623,892,600  1d0958cff9c8c0f0ac1e8a697c69f2615e287bc299f07c4266548fd094ee6d69
 301   342  3,724,556,200  8113053d6a035b1e2a46a5ebcaa2268c1bd9186191bca20cf9e579beb98fee39
 320   361  3,894,442,656  f69189fd2ae5782c12ce03945735129d6710d2a5eff00614a3abe2521afaf95b
  32    73  3,391,124,152  a91a678eb9b726bf23701e21bd01df123d4a6d3ac0d75c8471d20268c1710d59
  40    81  3,391,124,152  e22b0c2de2277d687e8b770ee06a01ee7d76a88c17b5f15ad26cf8589ff990d9
 117   158  3,221,237,864  ecc582838186b0962a1762f64b3f82d63be9c8649edc40f8819e5ef48ea90ad5
 173   214  3,221,237,864  f2855d8f4c52b8d1f0d50afaa780dc881200bd3f457f25c474a0e1dc2dca1158
 260   301  3,221,237,864  b93fbaa9d63c1b9a64aea99577b77865822efef035d0225f4d9ec02ce2206824
   9    51  3,221,237,672  7a87fcefc8f6356ad6c5639a841a94b0ae4c7aa9db03c1bd4cd4ca96b903bd9d
```

[完整 CSV 记录](evidence/results.csv)同时列出每个文件头的 SHA-256、仓库公布的整文件校验值与本地计算值。

</details>

## 哪些说法仍待证实

**代码失窃与权重外泄。** [谷歌 12 月 29 日公告](https://blog.google/innovation-and-ai/technology/safety-security/unauthorized-exfiltration-testing-environment/)与 [Alphabet 的 8-K 报告第 1.05 项](https://www.sec.gov/Archives/edgar/data/1652044/000165204426000091/goog-20261224.htm)确认，入侵者在 12 月 24 日至 25 日复制了 Gemini 4 Carbon 和 Hydrogen 部分版本的代码。两份披露均未说明攻击者是否取得权重。本次核验无法判断攻击者拿走了什么。

**种子截图与仓库。** [X 原帖](https://x.com/taker_of_whizz/status/2137949486286811395)作者表示自己没有接触过权重，社区注释质疑截图中 5.02 TB 种子是否存在。[另一篇帖子](https://x.com/Edison_aware/status/2138140130053587031)指出了本次核查的 Hugging Face 仓库。仓库模型卡讲述了一个虚构故事，未找到谷歌发布这份权重的公告或授权复用的许可。

**社区结果与本地结果。** 在 [Hugging Face 第 2 号讨论](https://huggingface.co/ryo19731101/Futago-4-Carbon/discussions/2)中，KrisTHL181 报告复现了 3 个分片，piscesbody 随后报告复现了 18 个。定向核验参考了这些工作，并选取涉及更深网络层的第 331 个分片。社区结果没有并入本项目的置信计算。

**安全性。** 本地扫描器标出了 Git LFS 设置和 README 徽章链接，二进制文件头另行通过格式检查。核验时平台显示扫描未完成。[Hugging Face 的 ClamAV 扫描说明](https://huggingface.co/docs/hub/security-malware)列出的范围为小于 2 GB 的文件，该版本每个分片均超过 3 GB。清单中没有 Python 脚本或模型加载器。横幅图片、未抽样分片的内容及后续提交均未检查，仍无法排除恶意软件风险。

