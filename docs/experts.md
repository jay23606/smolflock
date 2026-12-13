# Experts

An expert is a model that is good at one thing, such as math or translating. Lend a
different one on each phone, and together they can do jobs that none of them can do
alone.

```bash
smolflock team "A box costs 550 taka. What do 7 boxes cost? Write a Python function for
it, and tell Rina in Bengali: \"The boxes cost ... taka. Thank you.\""
```

1. A device with a general model **plans**: it splits the job into steps.
2. Each step goes to the device with the **best expert** for it.
3. Every expert sees **the whole job and what is already done**.
4. SmolFlock **checks** each answer, and another device tries again if it fails.

If one model is enough, only one is used. If an expert leaves, a general model does its
part. All of this works today on the command line. The app does not have it yet.

## Lend an expert

`smolflock experts` lists the ones we have measured, with their size, their license and
where to download them.

| Expert | Good at | Size | License |
|---|---|---|---|
| `gemma-4-e2b` | everything, for strong devices | 3.1 GB | Apache 2.0 |
| `qwen3.5-2b` | everything, and planning | 1.3 GB | Apache 2.0 |
| `qwen2.5-math` | math | 1.0 GB | Apache 2.0 |
| `qwen2.5-coder` | code | 1.1 GB | Apache 2.0 |
| `translategemma` | translating | 2.5 GB | [Gemma Terms of Use](https://ai.google.dev/gemma/terms) |

Start the model with [llama.cpp](https://github.com/ggml-org/llama.cpp), and say which
expert it is:

```bash
llama-server -m Qwen2.5-Math-1.5B-Instruct-Q4_K_M.gguf --port 8080 --reasoning off
smolflock serve --expert qwen2.5-math --url http://localhost:8080/v1
```

Other devices need nothing. They learn from this one what it can do and how to ask it,
and `smolflock devices` shows it. One device in the flock should have a general model, so
that somebody can plan.

## Add an expert (no programming needed)

An expert is one folder with one `expert.yaml`. It holds no code.

```yaml
name: qwen2.5-math             # the same as the folder
description: Solves calculations and word problems step by step.

abilities:
  math: 80                     # how much of our exam it got right

system: Please reason step by step, and put your final answer within \boxed{}.
prompt: "{{task}}"
result:                        # how it marks its result
  after: \boxed{
  before: "}"

languages: [English, Chinese]

model:
  url: https://huggingface.co/.../resolve/<revision>/model.gguf
  bytes: 986048832
  sha256: 9614a50f...
  license: Apache 2.0
```

Put it into `~/.smolflock/experts/<name>/`, or into `experts/` here and open a pull
request.

| Field | Meaning |
|---|---|
| `name`, `description` | Required. Name: a-z, 0-9, dots and dashes |
| `abilities` | Required. What it can do, with its score from 0 to 100, or empty if nobody has measured it |
| `system` | Its instructions, if it was trained with some |
| `prompt` | How it wants to be asked. `{{task}}` is the job, the results so far and its part of it. `{{text}}` and `{{to}}` are only the text and the language of a translation |
| `temperature` | Replaces ours |
| `result` | The text right before and right after its result |
| `languages` | What it understands, if that is little. A job in another language is translated for it |
| `template_args` | Values for the chat template of the model. `{{from_code}}` and `{{to_code}}` are language codes such as `bn` |
| `model` | The exact file. The address has to name a revision, so that everybody gets the file that was measured |

**Abilities we know:** `general`, `plan`, `math`, `code` and `translate`. You can invent a
new one, such as `law-bd`. The planner then reads your `description` to find out what it
is for, so write it as "answers questions about the law of Bangladesh".

## The exam

Scores only mean something if everybody takes the same exam. Ours is in
[`tools/experts`](../tools/experts):

| Ability | Exam | Score |
|---|---|---|
| `math`, `code`, `translate` | `fields.py` | Percent right, and for translations the mean chrF of Bengali and Spanish |
| `plan` | [`team_plans.dart`](../tools/team_plans.dart) | Percent of plans that make sense |

A new expert should beat the one it replaces, or be smaller. Please do not tune a prompt
on the questions of the exam.

The exam is young: 20 programs, 32 calculations and 90 sentences. More and better
questions help as much as new experts.

## What to expect

[We measured it](benchmarks.md#a-real-team-of-experts). In short:

- Experts help phones. A computer that runs Gemma 4 E2B does these jobs better alone, and
  then SmolFlock does not split them.
- Many small experts do not become one genius. They know more **kinds** of things.
- Steps run one after the other, because each one needs the last. A team is not faster.
- Translating money goes wrong at times: TranslateGemma often turns "টাকা" into "rupees".
