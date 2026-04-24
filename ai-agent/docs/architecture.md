# Architecture

A one-page view of how the Chrome extension, the local FastAPI backend,
and the AI provider tabs interact during a full goal → commit cycle.

## Components

```mermaid
flowchart LR
  subgraph Browser["Chrome (your profile)"]
    POPUP["Popup<br/>(popup.html/js)"]
    PANEL["IDE Panel<br/>(ui/panel.html/js)"]
    BG["Service Worker<br/>(background.js)"]
    CS["Content Scripts<br/>(content.js + adapters/*)"]
    subgraph Tabs["Provider tabs (your sessions)"]
      CHATGPT["chatgpt.com"]
      DEEPSEEK["chat.deepseek.com"]
      QWEN["chat.qwen.ai"]
      GEMINI["gemini.google.com"]
    end
  end

  subgraph Local["Local machine"]
    API["FastAPI backend<br/>:8765"]
    WATCH["watchdog<br/>file watcher"]
    GIT["git CLI"]
    SHELL["Allow-listed shell<br/>(npm/python/cargo/...)"]
    FS[("projects/<br/>memory/<br/>logs/")]
  end

  POPUP -- "AGENT_START / PAUSE / STOP" --> BG
  PANEL <-- "approval / state / logs" --> BG
  BG <-- "WS /ws (status, log, diff,<br/>file_external_update, ...)" --> API
  BG -- "REST: /read_file /write_file<br/>/execute /run_tests /git/* /memory/*" --> API
  BG -- "AI_SEND { provider, prompt }" --> CS
  CS -- "isLoggedIn / sendPrompt /<br/>waitForResponse / extractResponse" --> Tabs
  CS -- "AI_RESPONSE { text }" --> BG

  API --> FS
  API --> SHELL
  API --> GIT
  WATCH --> API
  FS -. "external edits" .-> WATCH
```

## Goal → commit sequence

```mermaid
sequenceDiagram
  autonumber
  actor User
  participant Popup
  participant BG as Service Worker
  participant CS as Content Script
  participant Provider as AI Tab (ChatGPT/...)
  participant API as Backend (:8765)
  participant FS as Project FS

  User->>Popup: enter goal, Start
  Popup->>BG: AGENT_START { goal, project }
  BG->>API: POST /project/select
  BG->>API: POST /state/PLANNING
  BG->>CS: AI_SEND { provider=chatgpt, planning prompt }
  CS->>Provider: type prompt + click send
  Provider-->>CS: streaming response
  CS-->>BG: AI_RESPONSE { JSON plan }
  BG->>BG: extractJSON(plan)
  BG->>API: POST /state/EXECUTING

  loop for each step
    BG->>BG: gateApproval (write_file / execute_command)
    BG-->>User: approval_request (panel)
    User-->>BG: approve / reject
    alt approved
      BG->>API: POST /write_file or /execute or /run_tests
      API->>FS: apply change / spawn proc
      API-->>BG: WS log + result
    else rejected
      BG->>BG: skip step + persist to approval_history
    end
    alt step failed
      BG->>CS: AI_SEND { provider=qwen, debug prompt }
      CS-->>BG: fix step (JSON)
      BG->>API: POST /execute /write_file (retry)
    end
  end

  BG->>API: POST /git/commit { message }
  API->>FS: git add -A && git commit
  API-->>BG: { sha }
  BG->>API: POST /state/DONE
  BG-->>User: status=DONE in panel
```

## State machine

```mermaid
stateDiagram-v2
  [*] --> IDLE
  IDLE --> PLANNING: Start
  PLANNING --> EXECUTING: plan parsed
  PLANNING --> FAILED: planner error
  EXECUTING --> WAITING_APPROVAL: needs human OK
  WAITING_APPROVAL --> EXECUTING: approve
  WAITING_APPROVAL --> PAUSED: reject + pause
  EXECUTING --> FIXING: step failed
  FIXING --> EXECUTING: fix applied
  EXECUTING --> PAUSED: user pause
  PAUSED --> EXECUTING: resume
  EXECUTING --> DONE: all steps done
  EXECUTING --> FAILED: max iterations / unrecoverable
  DONE --> IDLE
  FAILED --> IDLE
```

## Routing matrix

| Task kind     | Primary provider | Fallback order                     |
|---------------|------------------|------------------------------------|
| `planning`    | ChatGPT          | DeepSeek → Gemini → Qwen           |
| `coding`      | DeepSeek         | ChatGPT → Gemini → Qwen            |
| `debugging`   | Qwen             | DeepSeek → ChatGPT → Gemini        |
| `long_context`| Gemini           | DeepSeek → ChatGPT → Qwen          |

Configured in `extension/config.json` (`routing` + `fallbackOrder`). The
service worker tries providers left-to-right and surfaces the first
successful response.

## Trust boundaries

- Browser ↔ Backend: plain HTTP/WS on `127.0.0.1:8765`. Never expose
  publicly.
- Backend ↔ Shell: every command is parsed with `shlex`, the binary must
  be in `ALLOWED_BINARIES`, and `&&`, `;`, `|`, redirects, `$()`,
  backticks, `sudo`, `rm -rf`, `--privileged`, etc. are rejected.
- Backend ↔ FS: every path is resolved under the active project root via
  `safe_resolve`; traversal raises `PermissionError`.
- Browser ↔ AI sites: the extension reuses your existing logged-in tabs;
  no API keys leave your machine.
