# 🧘‍♂️ guruwhip — whip out the guru for a tale

[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
![Built with: Bash](https://img.shields.io/badge/built%20with-Bash-1f425f.svg)
![UI: whiptail](https://img.shields.io/badge/UI-whiptail-blueviolet.svg)
![Persistence: SQLite3](https://img.shields.io/badge/persistence-SQLite3-lightgrey.svg)
![Language Model Ready](https://img.shields.io/badge/LLM-ready-brightgreen.svg)
![Meditation Mode](https://img.shields.io/badge/mode-guru%20meditation-orange.svg)
![Streaming Support](https://img.shields.io/badge/streaming-yes-blue.svg)
![100% Bash Irony](https://img.shields.io/badge/irony-100%25-critical.svg)

---

## 🌶 What Is This?

`guruwhip.sh` is a **ChatGPT-style terminal client** for things like local LLMs, written entirely in **Bash**, `whiptail`, `jq`, and a suffusion of... purplish pink actually.

It talks to **Ollama**, **OpenAI-compatible APIs**, or anything that speaks “OAI-like JSON.”  
It remembers your chats in SQLite, can dump requests and responses for chat endpoint debugging, even read its own answers aloud.

And yes, it uses **whiptail**, the same utility normally used for ancient Debian install menus.  
That’s part of the joke.

---



## 😅 Why This Exists

Because sometimes you wake up and think:
> “What if I made a conversational AI client using the same dialog system as a 1998 firmware installer?”
![TTY aesthetic](imgs/whiptailinwhiptail_640.png)


`guruwhip` is that intrusive thought, realized.

---

## 💡 Highlights

| Feature | Why it’s Cool / Ridiculous |
|----------|-----------------------------|
| 🧠 **Full Chat UI in Bash** | Menus, prompts, pagination — all driven by `whiptail`. You’ll feel like you’re chatting with your BIOS. |
| 💾 **SQLite "Memory"** | Stores every conversation and lets you branch, rename, and replay them — yes, via SQL commands run from Bash. |
| 🧩 **Largely-Model Agnostic** | Works with Ollama, OpenAI like things etc. — anything with an `/api/chat` endpoint. |
| 🧘 **Meditation Mode** | Asks the model to generate “Guru Meditations” — short poetic reflections. Enlightenment not guaranteed. |
| 🗣️ **Text-to-Speech** | Uses whatever TTS engine you have installed (`say`, `espeak`, `spd-say`, or `flite`) to literally _speak_ wisdom into the void. |
| ⏳ **Streaming or Paginated Output** | It can stream responses in real time to the terminal — or paginate them through `whiptail` like an interactive novel from pink-colored hell. |
| 🧩 **System Prompts & Branching** | Manage “personalities” or fork conversations into alternate universes — turn the guru into a dog that only answers you with a frustrating series of excited barks. |
| 🤔 **Introspective** | Can dump requests, history buffer, and responses to the terminal while you're whip(tail)ing around at moderate speeds. |

## 🧭 Menu Overview

When you launch `guruwhip.sh`, you’re greeted by its grand creation —  
a `whiptail` menu that somehow manages to be both **interactive** and **painfully nostalgic**.

```
┌────────────────────────────────────────────┐
│                guruwhip                    │
│────────────────────────────────────────────│
│ new       → Start a new guru chat          │
│ resume    → Continue a saved chat          │
│ recite    → Read back an old conversation  │
│ branch    → Fork a chat into a new path    │
│ rename    → Rename an existing chat        │
│ delete    → Delete a chat permanently      │
│ model     → Pick a model (e.g. llama3.2)   │
│ meditate  → Generate a "Guru Meditation"   │
│ system    → Manage system prompts          │
│ exit      → Leave the temple               │
└────────────────────────────────────────────┘
```

Below is what each menu item actually does (and occasionally why it exists):

| Menu Item | Description |
|------------|-------------|
| **new** | Starts a fresh conversation. You’ll be prompted to name it; the session is saved in SQLite and associated with the current model. |
| **resume** | Picks a saved chat from the database and resumes where you left off, memory and all. |
| **recite** | Displays a saved chat line-by-line — paginated, formatted, optionally spoken aloud if `--yammer` is on. Think of it as story time with your terminal. |
| **branch** | Duplicates a previous chat (and its messages) into a new branch so you can take the conversation in a new direction. |
| **rename** | Renames an existing chat entry without breaking the database. |
| **delete** | Deletes a chat and all of its messages — a digital act of non-attachment. |
| **model** | Lets you switch to another LLM model (local or remote) without restarting the script. |
| **meditate** | Invokes the built-in “Guru Meditation” mode — generates short, reflective prose on a given theme (e.g. *patience*, *impermanence*). |
| **system** | Opens the **System Prompt Manager**. Create, view, delete, or select custom “personas” (system prompts) for the Guru. |
| **exit** | Exits the program gracefully. The Guru bows silently and disappears. |

---

### 🧰 System Prompt Manager

From the **system** menu, you can:

| Action | Description |
|---------|-------------|
| **select** | Choose an active system prompt from stored prompts. |
| **add** | Create a new system prompt (name + content). |
| **list** | View existing prompts (truncated to the first 60 characters). |
| **delete** | Permanently remove a stored prompt. |
| **clear** | Unset the current active system prompt. |
| **back** | Return to the main menu. |

Each system prompt is saved in the `system_prompts` table.  
Selecting one will prepend it as the first message in the model’s context, effectively setting the “personality” or “tone” of the Guru.

---

### 📜 Recitation Mode

When you pick **recite**, `guruwhip`:
1. Queries the chat history from SQLite.
2. Labels each line as either 🧑 **You:** or 🧘 **Guru:**.  
3. Wraps it to 80 columns.
4. Displays it page-by-page in `whiptail` (with “Next / Prev / Exit” options).
5. Optionally speaks each page aloud if `--yammer` is enabled.

It’s like watching the past unfold one dialog box at a time.

---

### 🔁 Branching Chats

The **branch** command:
1. Copies all messages from a chosen chat.
2. Creates a new chat ID and name.
3. Lets you continue from that forked point — effectively time travel, but in Bash.

---

### ☸️ Why a Menu?

Because typing commands would’ve been too easy.  
Also because `whiptail` was just *sitting there*, quietly daring someone to build a chat client around it.

```
It looks like an installer.
It behaves like a database client.
It is, in fact, a guru.
```
└────────────────────────────────────────────┘


---

## 🧰 Dependencies

You’ll need:
`whiptail jq curl sqlite3`

You won't need:
`dialog nodejs electron kubeflow`

Decidedly optional:
`glow espeak`

---

## 🚀 Quickstart

```bash
`chmod +x guruwhip.sh
./guruwhip.sh
```

Or, if you already know what you’re doing (and why):
```bash
./guruwhip.sh -H macmini.local -p 11434 -r -y -d -Hh -m 'llama3.2'
```

---

## 🧱 Architecture (Such As It Is)

```
┌────────────────────────────┐
│        whiptail UI         │
│ (ancient yet unvanquished) │
└────────────┬───────────────┘
             │
        bash functions
             │
        jq + curl + sqlite
             │
         OAI-like API
   (Ollama, OpenAI, etc.)
```

---

## 🧩 Options

| Flag | Description | Default |
|------|--------------|----------|
| `-m`, `--model` | Model name | `llama3.2` |
| `-H`, `--host` | API host | `127.0.0.1` |
| `-p`, `--port` | API port | `11434` |
| `-e`, `--endpoint` | API endpoint | `/api/chat` |
| `-s`, `--stream` | Stream responses live | Off |
| `-M`, `--markdown` | Render Markdown via `glow` | Off |
| `-D`, `--db` | SQLite path | `/tmp/guruwhip_guru.db` |
| `-y`, `--yammer` | Text-to-speech mode | Off |
| `-r`, `--http-requests` | Dump HTTP requests | Off |
| `-d`, `--http-dump` | Dump HTTP responses | Off |
| `-Hh`, `--history-dump` | Dump conversation JSON | Off |

---

## 💾 Data Model

SQLite tables:
- `chats` — list of sessions  
- `messages` — messages per chat  
- `branches` — chat forks  
- `system_prompts` — stored “personalities”

Because if you’re already using `whiptail`, who needs a vector database (yet)?

---

## 🧘 Meditation Mode

Invoke the Guru:

```bash
./guruwhip.sh --meditate
```

Then provide a theme like:
> “impermanence” or “procrastination.”

The Guru responds in short, reflective prose.  
Optionally, it speaks the words aloud using your system’s TTS.

---

## 🤔 Why Whiptail?

- It redraws screens slower than enlightenment arrives.  

---

## 🧡 License

MIT

> “Should I have used Python for this?”  
> “Yes.”  
> “But I didn’t.”
> — The Guru
---



