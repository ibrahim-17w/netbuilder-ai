# Memory, context, and what "verified" means

Three different things are often called "the app remembers" or "the app
checked it". They are separate, and keeping them separate is what makes the
answers trustworthy.

## 1. Memory (the app's own state)

No model is required for any of this. It lives in the local SQLite store and
in the conversation state, and survives closing the app:

| Layer | What it holds | Where it is used |
| --- | --- | --- |
| Transcript | Every turn of the conversation | Reopened chats, the offline assistant's history |
| Session state | Focus devices, current problem, findings, changes made, produced `.pkt` files, pending questions, the design brief | Follow-ups like "what about its gateway?" |
| Standing plan | The current network as structured JSON, plus the previous revision | "add 2 PCs to it" edits the same lab |
| Conversation summary | A bounded block of the turns that no longer fit: the original request, recent asks, technical values, and the assistant's last answer | Long conversations |
| Long-term memory | Learned rules, taught phrasings, past builds and corrections | Retrieval across conversations |
| Misparse ledger | Corrections the user made, with the wording that caused them | The Memory screen's review queue |

The summary is deliberately bounded. It keeps the original request, the newest
asks and the structured facts - not the whole conversation - because a summary
that grows forever eventually crowds out the live turns it is supposed to
protect.

## 2. Context (what a model can read in one request)

Two numbers matter and they are not the same:

- **Chat context budget** (Settings, 256k by default, up to 1M) - the most the
  app is willing to send.
- **Runtime context window** - what the inference server actually allocates.

The app probes the runtime (`/props` on llama.cpp, `/api/ps` and `/api/show` on
Ollama), plans against the smaller of the two, and compacts older turns into
the summary when they do not fit. Ollama's default is 4096 tokens and its
OpenAI-compatible endpoint ignores a per-request `num_ctx`, which is why a chat
can feel like it forgets after one or two turns even with a 256k setting.

To raise it:

- Ollama: set `OLLAMA_CONTEXT_LENGTH=32768` (or more) and restart it, or bake
  `PARAMETER num_ctx 32768` into the Modelfile.
- Any runtime: Settings > Runtime context window, when it cannot be probed.

When the runtime window is small, the chat shows a notice with the exact fix.

**With no model at all**, there is no context window: the offline assistant
reads the full history and the app's own state directly.

## 3. Verification (what was actually proven)

Each requirement is tracked separately at four levels:

1. **Modeled in the plan** - the design contains it (a VLAN exists, an address
   is assigned).
2. **Generated into the artifact** - the compiler was asked to write it.
3. **Read back from the saved file** - an independent decoder read the saved
   bytes and observed it. This is bound to the artifact's SHA-256, the plan
   revision, the requirement set and the action identity, so old evidence
   cannot outvote a newer file.
4. **Live checked** - a probe ran against a running simulator or network.

Only levels 3 and 4 count as delivery evidence, and level 3 never implies
level 4. A timeout is never proof that traffic was blocked. A VLAN tag or a
natural-language note is never proof that two VLANs are isolated. When a
property cannot be read or tested, it is reported **unverified**, not passed.

The UI keeps the same split: `Understood` describes the extracted
requirements, `Changed` the committed edit, `Saved file` the read-back
evidence, and `Live checks` the runtime probes.
