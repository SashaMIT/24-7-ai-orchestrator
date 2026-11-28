# 09 · Choosing your local AI engine

The wrong engine can make good hardware feel slow, run hot while idle, or fall over when several agents ask at once. A local model needs an engine: the program that loads the model and answers requests. Which one fits depends mostly on your hardware and on how many requests arrive at once. This page compares the common choices, says what this lab uses and why, and shows how to measure an engine yourself.

## The engines at a glance

Engines change fast, and a comparison full of speed claims would be out of date within months. So this table sticks to general, well-known traits. Check each engine's docs before you decide.

| Engine | Best hardware | Ease of setup | Many users at once | One model across machines | OpenAI-compatible API | When to pick it |
|---|---|---|---|---|---|---|
| **[TensorFold](https://github.com/ashhart/TensorFold)** | Apple Silicon (Metal), NVIDIA (CUDA); also Vulkan | Moderate: check its docs | Yes, measured in this lab (see below) | Yes: this lab splits one model across two Mac Studios, and another across four DGX Sparks | Check its docs | You want a very large model split across several machines |
| **[MLX](https://github.com/ml-explore/mlx) ([mlx-lm](https://github.com/ml-explore/mlx-lm))** | Apple Silicon | Easy: a Python package | Basic: check its docs | Possible with [MLX](https://github.com/ml-explore/mlx)'s distributed support: check its docs | Yes (`mlx_lm.server`) | A quick start on one Mac |
| **[MLX-Serve](https://github.com/ddalcu/mlx-serve)** | Apple Silicon | Check its docs | Check its docs | Check its docs | Check its docs | An MLX-based server to compare against; this lab tested it |
| **[llama.cpp](https://github.com/ggml-org/llama.cpp)** | Almost anything: CPU, Apple Silicon, NVIDIA, other GPUs | Moderate | Yes, with parallel slots in `llama-server` | Possible with its RPC backend: check its docs | Yes (`llama-server`) | Mixed or modest hardware, quantised GGUF models |
| **[Ollama](https://github.com/ollama/ollama)** | Mac, Linux, Windows; Apple Silicon and NVIDIA | Easiest | Some: built for convenience, not high throughput | No | Yes (`/v1`) | Your first local model, in minutes |
| **[LM Studio](https://lmstudio.ai)** | Desktop: Mac, Windows, Linux | Easiest, with a graphical app | Limited | No | Yes (local server) | You prefer an app to the command line |
| **[vLLM](https://github.com/vllm-project/vllm)** | NVIDIA GPUs (others: check its docs) | Moderate to hard | Excellent: built to batch many requests | Yes, across GPUs and across machines | Yes | Many requests at once on NVIDIA |
| **[SGLang](https://github.com/sgl-project/sglang)** | NVIDIA GPUs (others: check its docs) | Moderate to hard | Excellent | Yes: check its docs | Yes | Many requests on NVIDIA, as an alternative to [vLLM](https://github.com/vllm-project/vllm) |

Whatever you pick, you will want to change it one day without rewriting your scripts. So expose it as an OpenAI-compatible endpoint (`http://HOST:PORT/v1`) if it can. Then every script and agent tool in this repo can use any engine the same way.

## What this lab uses, and why

The owner's two groups of machines have different hardware and different jobs, but the same need: one model too large for a single box, split across several. That led to the same engine on both.

| Machines | Model | Engine | Slots it can fill |
|---|---|---|---|
| 4 x NVIDIA [DGX Spark](https://www.nvidia.com/en-us/products/workstations/dgx-spark/) | [DeepSeek V4 Flash](https://huggingface.co/deepseek-ai) | **[TensorFold](https://github.com/ashhart/TensorFold)** (no-spin build), the model split across all four over an RDMA ring on the fast switch | Building or reviewing, plus designs |
| 2 x Mac Studio (Apple M5 Ultra, 512 GB each) | [GLM-5.3-Flash](https://huggingface.co/zai-org) (320B mixture-of-experts, 18B active) | **[TensorFold](https://github.com/ashhart/TensorFold)**, the model split across both Macs | Building or reviewing, beside the Studios' own builds and full test runs |

[TensorFold](https://github.com/ashhart/TensorFold) is an open LLM inference engine for Metal, CUDA and Vulkan, maintained by GitHub user [ashhart](https://github.com/ashhart). [TensorFold](https://github.com/ashhart/TensorFold)'s maintainer added the lab's M5 Ultra results to [TensorFold](https://github.com/ashhart/TensorFold)'s recipe table, credited to SashaMIT.

**On the Sparks,** DeepSeek may be building or reviewing at any hour, all day and all night, so it must run steadily and cool. [TensorFold](https://github.com/ashhart/TensorFold) splits the model across all four Sparks over an RDMA ring on the fast switch. The lab ran [vLLM](https://github.com/vllm-project/vllm) on the Sparks before moving to [TensorFold](https://github.com/ashhart/TensorFold); [vLLM](https://github.com/vllm-project/vllm) remains a strong general choice for NVIDIA serving (see the table). Each Spark runs one job at a time, for heat and for clean results (see [16 · Heat and power](16-heat-and-power.md)).

Engines that link machines often keep threads spinning, checking for new data as fast as they can so they react instantly. That costs heat even when nothing is happening: the old build in this lab busy-spun 3 CPU threads per Spark even when idle. In the current "no-spin" build, [TensorFold](https://github.com/ashhart/TensorFold)'s RDMA ring proxies "nap" after 1 second idle (the setting `TF_RDMA_IDLE_MS`, default 1000), so idle boards run cooler.

> **Your choice:** a shorter nap (a lower `TF_RDMA_IDLE_MS`) wakes faster but spins more; a longer one runs cooler but adds a little delay to the first request after a quiet spell. The default suits a lab where jobs arrive every few minutes. Check [TensorFold](https://github.com/ashhart/TensorFold)'s docs for the current options.

**On the Mac Studios,** [TensorFold](https://github.com/ashhart/TensorFold) serves GLM-5.3-Flash across both machines. The owner published the results in a public repo: [GLM-5.3-Flash at 141 tok/s on two Mac Studio M5 Ultras](https://github.com/SashaMIT/GLM-5.3-Flash-320B-MoE-141-tok-s-on-2x-Mac-Studio-M5-Ultra-512GB), with prefill speed, output speed and multi-user throughput. A fresh agent given only that public repo reproduced its one-Mac result. The lab also tested [MLX-Serve](https://github.com/ddalcu/mlx-serve) as a comparison.

With 512 GB of unified memory each, enough for 300B+ mixture-of-experts weights alongside other work, the Mac Studios serve GLM for building or reviewing, run builds, and run full test suites, at the same time with care. When a full test run is going, it comes first, because receipts are what let changes merge.

## Coding, reviewing, or both

An engine choice is not a role choice. Once a model is served locally with unlimited tokens, it can write code, review it, or do both, and the lab moves it between roles as needs change. DeepSeek on the Sparks and GLM on the Studios can each take a builder or a reviewer slot, through the same builder lane and review rules as any cloud model.

A large-memory machine can also do several jobs at once: a Mac Studio with 512 GB can serve a model while running builds and tests, and the owner approved that. A model beside a full test suite slows the test run, though, so protect the test run (fresh checkout at the exact commit, its own build folder), cap builds while it runs, and give each machine a main job.

Before trusting a local model in either role, measure it against a trusted one. The method is the known-bug benchmark in [04 · Pipeline](04-pipeline.md#the-known-bug-benchmark); the lab's own numbers and rules are in [07 · Lessons, section 12](07-lessons.md#12-running-local-models-as-coders-and-reviewers).

### Driving a local model as a builder or agent reviewer

A plain chat call is enough for a review that only reads a brief, but building needs an agent: a program that lets the model read files, edit them and run commands in a loop. The lab drives DeepSeek on the Sparks with [oh-my-pi](https://github.com/can1357/oh-my-pi) (`omp`), an open-source coding agent CLI, pointed at the local OpenAI-compatible endpoint. The same CLI runs local agent reviews. The shape of the call:

```bash
omp -p --no-session --cwd <worktree> --model <provider>/<model> "<spec text>"
```

The provider is configured to point at your local endpoint and its API key; see omp's docs for the provider configuration. [scripts/run-build.sh](../scripts/run-build.sh) has a `local-omp` kind, called with the model's real family in front (for example `deepseek:local-omp`, so the cross-family review rule still knows who built it), that runs exactly this under the machine's lock (one job per machine), with the spec plus the pre-flight checklist as the prompt, and [scripts/run-review.sh](../scripts/run-review.sh) has a matching `local-omp` reviewer. Two habits from the lab apply: give the agent the narrowest working folder (its worktree, never the office folder), and keep local build specs small and focused, because very large jobs on a local model tend to time out.

> **Your choice:** use your local model where it is strongest. A model that writes well but reviews leniently makes a better builder (with a reviewer from another family); one that reads carefully makes a better reviewer.

## How to choose in five questions

Most engine choices come down to five questions. Answer them in order, because each one narrows the next:

1. **What hardware do you have?** Apple Silicon points to [TensorFold](https://github.com/ashhart/TensorFold), [MLX](https://github.com/ml-explore/mlx), [llama.cpp](https://github.com/ggml-org/llama.cpp), [Ollama](https://github.com/ollama/ollama) or [LM Studio](https://lmstudio.ai). NVIDIA points to [TensorFold](https://github.com/ashhart/TensorFold), [vLLM](https://github.com/vllm-project/vllm) or [SGLang](https://github.com/sgl-project/sglang) for serving, or [llama.cpp](https://github.com/ggml-org/llama.cpp) and [Ollama](https://github.com/ollama/ollama) for simplicity.
2. **One user or many?** One person or one agent at a time: almost any engine works. A queue of agents and reviewers: pick an engine built for batching ([vLLM](https://github.com/vllm-project/vllm), [SGLang](https://github.com/sgl-project/sglang)), or measure multi-user throughput before you commit.
3. **Does the model fit on one machine?** If not, you need an engine that splits a model across machines ([TensorFold](https://github.com/ashhart/TensorFold) in this lab, on both Apple Silicon and the Sparks; [vLLM](https://github.com/vllm-project/vllm) or [SGLang](https://github.com/sgl-project/sglang) are common on NVIDIA), or a smaller or more quantised model.
4. **How much setup time do you have?** [Ollama](https://github.com/ollama/ollama) or [LM Studio](https://lmstudio.ai) take minutes. [vLLM](https://github.com/vllm-project/vllm), [SGLang](https://github.com/sgl-project/sglang) and building an engine from source take longer, but pay off when the box runs all night.
5. **What do your tools speak?** If your agent tools expect an OpenAI-compatible API, make sure the engine offers one, or put a small proxy in front of it.

> **Your choice:** a good path is to start with [Ollama](https://github.com/ollama/ollama) or [LM Studio](https://lmstudio.ai) to learn, then move to the engine that fits your hardware once you know which jobs you will run locally.

## Measure it yourself

Published numbers rarely match your hardware, model and prompts, and an engine that is fast for one user may crawl for eight. Measure before you rely on one. A fair measurement controls what changes between runs and reports each kind of speed separately:

- **Same prompts every time.** Keep a fixed set of real prompts, short and long, and save them with the results (a file plus its checksum).
- **Several runs, report the median.** One run is noise. Warm the model up first.
- **Report the quantisation.** A 4-bit and an 8-bit build of the same model are different experiments.
- **Report prefill and output speed separately.** Prefill (reading the prompt) and output (writing the answer) behave very differently, and agents send long prompts.
- **Report time to first token.** It is what a person or an agent waits for before anything happens.
- **Report single-user and multi-user separately.** Throughput with eight requests at once tells you nothing about one request, and the reverse.
- **Measure on a quiet machine.** A model sharing a GPU with another job, or a test suite running beside it, changes the numbers.
- **Publish the method with the numbers,** so others can reproduce them.

The owner's [GLM-5.3-Flash results repo](https://github.com/SashaMIT/GLM-5.3-Flash-320B-MoE-141-tok-s-on-2x-Mac-Studio-M5-Ultra-512GB) is a worked example of this method, and a fresh agent reproduced its one-Mac result from the repo alone.

## Model licences

A model you are not allowed to use for business is a liability, however good it is. Open models come with different licences: some allow any use, some restrict commercial use, user counts, or how outputs may be used to train other models. The engine's licence and the model's licence are separate. So **check each model's licence before business use,** check the engine's too, and keep a note of which licence each model in your lab has.

Next: [10 · Costs](10-costs.md)
