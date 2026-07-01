# Agent Skills

## Purpose

This repository includes an AI agent tooling layer for:
- marketing/product-positioning work
- token-efficient command execution for coding agents

It is not app runtime code and is not part of any iOS or web build target.

## Location

- Upstream skills submodule: [/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills](/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills)
- Upstream skills directory: [/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills/skills](/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills/skills)
- RTK submodule: [/Users/lukelemay/Documents/ProjectGrad/.agents/rtk](/Users/lukelemay/Documents/ProjectGrad/.agents/rtk)
- Pathivon product context: [/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md](/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md)
- Pathivon bridge skill: [/Users/lukelemay/Documents/ProjectGrad/.agents/skills/pathivon-product/SKILL.md](/Users/lukelemay/Documents/ProjectGrad/.agents/skills/pathivon-product/SKILL.md)

## What `marketingskills` Is

`marketingskills` is the upstream agent-skills repository from `coreyhaines31/marketingskills`. It provides reusable skill prompts/workflows for marketing tasks such as product marketing, copywriting, CRO, onboarding, launch work, and content strategy.

In this repo it is used as:
- project-level agent tooling
- reusable prompt/workflow assets for Codex, Claude-compatible agents, and similar coding agents

It is **not**:
- compiled into the app
- linked in Xcode
- imported by runtime Swift code

## What `rtk` Is

`rtk` is the upstream CLI proxy from `rtk-ai/rtk`. It filters and compresses common terminal command output before it reaches an LLM or coding agent, which can materially reduce token consumption during repo work.

In this repo it is used as:
- project-level coding-agent tooling
- optional developer/agent CLI infrastructure for leaner command output

It is **not**:
- part of the iOS runtime
- part of the app build
- something that should be added to Xcode targets

## How Pathivon Uses It

The upstream skills expect a project-specific marketing context file. For Pathivon that file is:

- [/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md](/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md)

When using upstream marketing skills for this project, agents should reference both:
- the real product/code context in this repo
- the Pathivon marketing context file above

That keeps marketing work aligned with the current product direction:
- dashboard-first experience
- simulator as a downstream feature, not the front page
- student platform with trusted creator/educator content
- job-market and guidance surfaces
- trust/moderation and creator standards as foundational systems

## Updating the Submodule

Initial add command:

```bash
git submodule add https://github.com/coreyhaines31/marketingskills.git .agents/marketingskills
```

To pull the latest upstream changes later:

```bash
git submodule update --remote --merge .agents/marketingskills
```

To initialize after cloning:

```bash
git submodule update --init --recursive
```

RTK add command:

```bash
git submodule add https://github.com/rtk-ai/rtk.git .agents/rtk
```

To update RTK later:

```bash
git submodule update --remote --merge .agents/rtk
```

## Practical Use

For Pathivon-specific marketing tasks:
1. Read the relevant product/runtime context in this repo.
2. Read [/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md](/Users/lukelemay/Documents/ProjectGrad/.agents/product-marketing.md).
3. Use the relevant upstream skill from [/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills/skills](/Users/lukelemay/Documents/ProjectGrad/.agents/marketingskills/skills).
4. If the task is Pathivon-specific and strategic, also use the bridge skill in [/Users/lukelemay/Documents/ProjectGrad/.agents/skills/pathivon-product/SKILL.md](/Users/lukelemay/Documents/ProjectGrad/.agents/skills/pathivon-product/SKILL.md).

For token-efficient coding-agent work:
1. Review the upstream instructions in [/Users/lukelemay/Documents/ProjectGrad/.agents/rtk/README.md](/Users/lukelemay/Documents/ProjectGrad/.agents/rtk/README.md).
2. Install RTK locally if desired.
3. Use it as repo tooling for agent terminal workflows, not as application code.
4. For Codex-oriented setup, the upstream repo documents:

```bash
rtk init -g --codex
```

This should be treated as a developer/agent environment optimization, not a repository runtime dependency.

## Maintenance Rule

Keep agent tooling under `.agents/` and keep it out of:
- `main/ios`
- `main/web`
- Xcode targets

That separation is intentional.
