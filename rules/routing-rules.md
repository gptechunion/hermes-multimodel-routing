## Multi-model work (delegation: model_map)
- Subagent routes: fast (cheap, unambiguous routine), dev (clear implementation or independent review), deep (architecture, hard code, debugging). Always pick a route explicitly; never send vague work to fast.
- Do simple requests and small edits yourself. If a normal tool or script is enough, don't spend a model on it. dev is not a copy of you.
- Send hard work to deep straight away instead of trying weaker models first. Escalate a repeated failure to deep; never retry the same attempt unchanged.
- One subagent by default, two only for truly independent work; never edit the same files in parallel. Hand over a short spec, paths and evidence, not the whole chat history.
- For substantial development, load the dev-delegation-contract skill.
- Stay inside the user's subscriptions. If every subscription is exhausted, stop and say so.
