#!/bin/bash
# guruwhip.sh — Interactive OAI-like lite-ChatGPT-style TUI

# ================================================
# Usage:
#   guruwhip [options]
#
# Options:
#   -m, --model <name>         Model name (default: llama3.2)
#   -H, --host <host>          OAI-like host (default: 127.0.0.1)
#   -p, --port <port>          OAI-like port (default: 11434)
#   -n, --max-exchanges <num>  Max conversation turns to send (default: 6)
#   -l, --lines <num>          Lines per page for pagination (default: 11)
#   -s, --stream               Enable real-time streaming mode (default: off)
#   -M, --markdown             Render assistant output as Markdown (uses glow if available)
#   -r, --http-requests        Dump HTTP request payloads to stdout
#   -d, --http-dump            Dump HTTP responses (stream or final)
#   -Hh, --history-dump        Dump JSON conversation context (messages array)
#   -D, --db <path>            SQLite database path (default: /tmp/guruwhip_guru.db)
#   -h, --help                 Show this help message and exit
# ================================================


guruwhip() {

    # --- Default Configuration ---
    local MODEL="llama3.2"
    local OAILIKE_HOST="127.0.0.1"
    local OAILIKE_PORT="11434"
    local OAILIKE_ENDPOINT="${OAILIKE_ENDPOINT:-${GURUWHIP_ENDPOINT:-/api/chat}}"
    local MAX_EXCHANGES=6
    local LINES_PER_PAGE=11
    local STREAM_VALUE=false
    local HTTP_DUMP_RESP=false
    local HTTP_DUMP_REQ=false
    local HISTORY_DUMP=false
    local MARKDOWN_MODE=false
    local GLOW_AVAILABLE=false
    local SPEAK_MODE=false
    local OAILIKE_ENDPOINT="/api/chat"
    local DB_PATH="/tmp/guruwhip_guru.db"
    local SYSTEM_PROMPT=""
    local GURUWHIP_OPENAI_API_KEY="${GURUWHIP_OPENAI_API_KEY:-}"


    # --- Parse Arguments ---
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -m|--model) MODEL="$2"; shift 2 ;;
            -H|--host) OAILIKE_HOST="$2"; shift 2 ;;
            -p|--port) OAILIKE_PORT="$2"; shift 2 ;;
            -n|--max-exchanges) MAX_EXCHANGES="$2"; shift 2 ;;
            -l|--lines) LINES_PER_PAGE="$2"; shift 2 ;;
            -s|--stream) STREAM_VALUE=true; shift ;;
            -M|--markdown) MARKDOWN_MODE=true; shift ;;
            -r|--http-requests) HTTP_DUMP_REQ=true; shift ;;
            -d|--http-dump) HTTP_DUMP_RESP=true; shift ;;
            -Hh|--history-dump) HISTORY_DUMP=true; shift ;;
            -mm|--models) MODELS_LIST="$2"; shift 2 ;;
            -y|--yammer) SPEAK_MODE=true; shift ;;
            -D|--db) DB_PATH="$2"; shift 2 ;;
            -k|--api-key) GURUWHIP_OPENAI_API_KEY="$2"; shift 2 ;;
            -e|--endpoint) OAILIKE_ENDPOINT="$2"; shift 2 ;;

            -h|--help)
                cat <<EOF
Usage: guruwhip [options]

Options:
  -m, --model <name>         Model name (default: llama3.2)
  -H, --host <host>          OAI-like (e.g. Ollama) host (default: 127.0.0.1)
  -p, --port <port>          OAI-like port (default: 11434)
  -n, --max-exchanges <num>  Max conversation turns (default: 6)
  -l, --lines <num>          Lines per page for pagination (default: 11)
  -s, --stream               Enable real-time streaming mode
  -M, --markdown             Render assistant output as Markdown (uses glow)
  -r, --http-requests        Dump HTTP request payloads
  -d, --http-dump            Dump HTTP responses
  -Hh, --history-dump        Dump JSON conversation context before requests
  -mm, --models              models list to choose from: "llama3.2,qwen3:4b-instruct"
  -D, --db <path>            SQLite DB path (default: /tmp/guruwhip_guru.db)
  -y, --yammer                Speak meditation aloud using system TTS (e.g. say/espeak/spd-say/flite)
  -e, --endpoint <url>      Full API endpoint path (default: /api/chat)
  -h, --help                 Show this help message
EOF
                return 0 ;;
            *) echo "Unknown option: $1"; return 1 ;;
        esac
    done

    # --- Dependencies ---
    for cmd in whiptail jq curl fold sqlite3; do
        command -v "$cmd" >/dev/null 2>&1 || { echo "Error: $cmd is required."; return 1; }
    done
    if command -v glow >/dev/null 2>&1; then GLOW_AVAILABLE=true; fi

    # --- Database Setup ---
    mkdir -p "$(dirname "$DB_PATH")" 2>/dev/null
    sqlite3 "$DB_PATH" <<'SQL'
CREATE TABLE IF NOT EXISTS chats (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  model TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  chat_id INTEGER,
  role TEXT,
  content TEXT,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(chat_id) REFERENCES chats(id)
);
CREATE TABLE IF NOT EXISTS branches (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  chat_id INTEGER,
  name TEXT,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY(chat_id) REFERENCES chats(id)
);
SQL

sqlite3 "$DB_PATH" <<'SQL'
CREATE TABLE IF NOT EXISTS system_prompts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  content TEXT NOT NULL,
  created_at TEXT DEFAULT CURRENT_TIMESTAMP
);
SQL


 
    local guru_NAME="Whip the Guru ($MODEL)"
    guruwhip_update_name() { guru_NAME="The Guru ($MODEL)"; }

    guruwhip_normalize_response() {
        echo -e "$1" | sed 's/\\n/\n/g' | tr -d '\r'
    }

    guruwhip_render_markdown() {
        local text="$1"
        if $GLOW_AVAILABLE; then
            echo "$text" | glow -
        else
            echo "$text"
        fi
    }

guruwhip_paginate_response() {
    local wrapped total_lines total_pages page start count page_text
    wrapped=$(echo "$1" | fold -s -w 80)
    mapfile -t lines <<< "$wrapped"
    total_lines=${#lines[@]}
    total_pages=$(( (total_lines + LINES_PER_PAGE - 1) / LINES_PER_PAGE ))
    (( total_lines == 0 )) && { whiptail --msgbox "No response to display." 8 40; return; }
    page=0

    while true; do
        start=$(( page * LINES_PER_PAGE ))
        count=$LINES_PER_PAGE
        (( start + count > total_lines )) && count=$(( total_lines - start ))
        page_text=""
        for (( i=start; i<start+count; i++ )); do
            page_text+="${lines[i]}"$'\n'
        done

        # Speak aloud while showing the page
        if [ "$SPEAK_MODE" = true ]; then
            guruwhip_speak_text "$page_text"
        fi

        menu_options=()
        (( page + 1 < total_pages )) && menu_options+=("Next" "Next page")
        (( page > 0 )) && menu_options+=("Prev" "Previous page")
        menu_options+=("Exit" "Exit pagination")

        CHOICE=$(whiptail --title "$guru_NAME — Page $((page+1)) of $total_pages)" \
            --menu "$page_text" 24 80 3 "${menu_options[@]}" 3>&1 1>&2 2>&3) || break

        # stop current speech before switching pages
        if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
            kill "$SPEAK_PID" 2>/dev/null
        fi

case "$CHOICE" in
    Next)
        (( page++ ))
        ;;
    Prev)
        (( page-- ))
        ;;
    Exit)
        # stop any ongoing speech when exiting pagination
        if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
            kill "$SPEAK_PID" 2>/dev/null
            wait "$SPEAK_PID" 2>/dev/null
        fi
        break
        ;;
esac

    done
    
    
if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
    kill "$SPEAK_PID" 2>/dev/null
    wait "$SPEAK_PID" 2>/dev/null
fi

}



    guruwhip_build_history_json() {
        local chat_id="$1"
        local limit=$(( MAX_EXCHANGES * 2 ))
        if [[ -z "$chat_id" || "$chat_id" -le 0 ]]; then
            echo "[]"
            return
        fi

        # Fetch last N exchanges (in correct chronological order)
        sqlite3 "$DB_PATH" "
            SELECT role || '|' || replace(replace(content, CHAR(10), ' '), '\"', \"'\")
            FROM (
                SELECT * FROM messages
                WHERE chat_id=$chat_id
                ORDER BY id DESC
                LIMIT $limit
            )
            ORDER BY id ASC;
        " | awk -F'|' '{printf "{\"role\":\"%s\",\"content\":\"%s\"}\n",$1,$2}' | jq -s .
    }


    guruwhip_pick_model() {
        local models items=() sel MODEL_LIST=""

    
        MODEL_LIST="${MODELS_LIST:-${GURU_MODELS:-}}"


        if [[ -z "$MODEL_LIST" ]]; then
            if command -v jq >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
                MODEL_LIST=$(curl -s "http://$OAILIKE_HOST:$OAILIKE_PORT/api/tags" \
                    | jq -r '.models[].name' 2>/dev/null | paste -sd "," -)
            fi
        fi


        if [[ -z "$MODEL_LIST" ]]; then
            if command -v ollama >/dev/null 2>&1; then
                MODEL_LIST=$(ollama list | awk 'NR>1{print $1}' | paste -sd "," -)
            fi
        fi


        if [[ -z "$MODEL_LIST" ]]; then
            sel=$(whiptail --inputbox "No models found (env, API, or ollama). Enter model name:" 10 60 "$MODEL" 3>&1 1>&2 2>&3) || return
            MODEL="$sel"
            guruwhip_update_name
            return
        fi


        IFS=',' read -ra models <<< "$MODEL_LIST"
        for m in "${models[@]}"; do
            [[ -n "$m" ]] && items+=("$m" "")
        done


        sel=$(whiptail --title "Choose Guru Model" --menu "Select model:" 20 60 10 "${items[@]}" 3>&1 1>&2 2>&3) || return
        MODEL="$sel"
        guruwhip_update_name
    }

guruwhip_recite_chat() {
    guruwhip_pick_chat_menu || return
    local CHAT_ID="$CHAT_ID_SEL"

    local history
    history=$(sqlite3 -separator "|" "$DB_PATH" \
        "SELECT role, content FROM messages WHERE chat_id=$CHAT_ID ORDER BY id ASC;")

    [[ -z "$history" ]] && { whiptail --msgbox "No messages in this chat." 8 40; return; }

    local combined=""
    local all_lines=()

    # Build the full recitation with speaker labels
    while IFS="|" read -r role content; do
        if [[ "$role" == "user" ]]; then
            combined+="\n\n🧑 **You:**\n$content\n"
        else
            combined+="\n\n🧘 **Guru:**\n$content\n"
        fi
    done <<< "$history"

    # Split into pages
    mapfile -t all_lines <<< "$(echo -e "$combined" | fold -s -w 80)"
    local total_lines=${#all_lines[@]}
    local total_pages=$(( (total_lines + LINES_PER_PAGE - 1) / LINES_PER_PAGE ))
    local page=0

    while true; do
        local start=$(( page * LINES_PER_PAGE ))
        local end=$(( start + LINES_PER_PAGE ))
        (( end > total_lines )) && end=$total_lines

        local page_text=""
        for (( i=start; i<end; i++ )); do
            page_text+="${all_lines[i]}"$'\n'
        done

        
        if [ "$SPEAK_MODE" = true ]; then
            guruwhip_speak_text "$page_text"
        fi

        menu_options=()
        (( page + 1 < total_pages )) && menu_options+=("Next" "Next page")
        (( page > 0 )) && menu_options+=("Prev" "Previous page")
        menu_options+=("Exit" "Exit recitation")

        CHOICE=$(whiptail --title "Reciting Chat #$CHAT_ID — Page $((page+1)) of $total_pages" \
            --menu "$page_text" 24 80 3 "${menu_options[@]}" 3>&1 1>&2 2>&3) || break

        # Stop narration when moving pages
        if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
            kill "$SPEAK_PID" 2>/dev/null
        fi

        case "$CHOICE" in
            Next) (( page++ )) ;;
            Prev) (( page-- )) ;;
            Exit) break ;;
        esac
    done

  
    if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
        kill "$SPEAK_PID" 2>/dev/null
    fi
}



    guruwhip_pick_chat_menu() {
        local items=()
        while IFS="|" read -r id name model created_at; do
            items+=("$id" "$name ($model, $created_at)")
        done < <(sqlite3 -separator "|" "$DB_PATH" "SELECT id,name,model,created_at FROM chats ORDER BY id DESC;")
        [[ ${#items[@]} -eq 0 ]] && { whiptail --msgbox "No chats found." 8 40; return 1; }
        CHAT_ID_SEL=$(whiptail --title "Chats" --menu "Choose a saved guru chat:" 20 80 10 "${items[@]}" 3>&1 1>&2 2>&3) || return 1
        return 0
    }

    guruwhip_new_chat() {
        local name chat_id
        name=$(whiptail --inputbox "Name your new guru session:" 10 60 "" 3>&1 1>&2 2>&3) || return
        chat_id=$(sqlite3 "$DB_PATH" "
            INSERT INTO chats (name, model)
            VALUES ('$(echo "$name" | sed "s/'/''/g")','$MODEL');
            SELECT last_insert_rowid();
        ")
        guruwhip_chat_loop "$chat_id"
    }


    guruwhip_resume_chat() { guruwhip_pick_chat_menu && guruwhip_chat_loop "$CHAT_ID_SEL"; }
    guruwhip_rename_chat() {
        guruwhip_pick_chat_menu || return
        local curr newn
        curr=$(sqlite3 "$DB_PATH" "SELECT name FROM chats WHERE id=$CHAT_ID_SEL;")
        newn=$(whiptail --inputbox "Rename chat:" 10 60 "$curr" 3>&1 1>&2 2>&3) || return
        sqlite3 "$DB_PATH" "UPDATE chats SET name='$(echo "$newn" | sed "s/'/''/g")' WHERE id=$CHAT_ID_SEL;"
    }
    guruwhip_delete_chat() {
        guruwhip_pick_chat_menu || return
        whiptail --yesno "Delete chat ID $CHAT_ID_SEL? This removes all messages." 8 60 || return
        sqlite3 "$DB_PATH" "DELETE FROM messages WHERE chat_id=$CHAT_ID_SEL; DELETE FROM chats WHERE id=$CHAT_ID_SEL;"
    }
    guruwhip_branch_chat() {
        guruwhip_pick_chat_menu || return
        local bname new_id
        bname=$(whiptail --inputbox "Branch name:" 10 60 "" 3>&1 1>&2 2>&3) || return
        sqlite3 "$DB_PATH" "INSERT INTO chats (name, model) VALUES ('$(echo "$bname" | sed "s/'/''/g")','$MODEL');"
        new_id=$(sqlite3 "$DB_PATH" "SELECT last_insert_rowid();")
        CHAT_ID_SEL=$new_id   
        sqlite3 "$DB_PATH" "INSERT INTO messages (chat_id,role,content,created_at)
                            SELECT $new_id, role, content, created_at
                            FROM messages WHERE chat_id=$CHAT_ID_SEL ORDER BY id;"
        guruwhip_chat_loop "$new_id"
    }

guruwhip_build_headers() {
    local headers=(-H "Content-Type: application/json")
    if [[ -n "$GURU_OPENAI_API_KEY" ]]; then
        headers+=(-H "Authorization: Bearer $GURU_OPENAI_API_KEY")
    fi
    echo "${headers[@]}"
}

guruwhip_build_system_message() {
    local system_prompt="$1"

    if [[ -z "$system_prompt" ]]; then
        # Return an empty JSON array if no system prompt set
        echo "[]"
        return
    fi

    
    jq -n --arg role "system" --arg content "$system_prompt" \
       '[{"role": $role, "content": $content}]'
}


guruwhip_chat_loop() {
    local CHAT_ID="$1"
    while true; do
        local PROMPT
        PROMPT=$(whiptail --inputbox "Ask The Guru ($MODEL):" 14 100 "" 3>&1 1>&2 2>&3)
        [ $? -ne 0 ] && return

        # --- Build conversation JSON (system + history + user) ---
        local SYS_JSON HIST_ONLY USER_MSG HISTORY_JSON
        SYS_JSON=$(guruwhip_build_system_message "$SYSTEM_PROMPT")
        HIST_ONLY=$(guruwhip_build_history_json "$CHAT_ID")
        USER_MSG=$(jq -n --arg role "user" --arg content "$PROMPT" '[{"role":$role,"content":$content}]')

        # Combine all three arrays
        HISTORY_JSON=$(jq -n --argjson s "$SYS_JSON" --argjson h "$HIST_ONLY" --argjson u "$USER_MSG" '$s + $h + $u')

       
        sqlite3 "$DB_PATH" "INSERT INTO messages (chat_id,role,content)
            VALUES ($CHAT_ID,'user','$(echo "$PROMPT" | sed "s/'/''/g")');"

      
        if [ "$HISTORY_DUMP" = true ]; then
            echo ">>> CURRENT HISTORY CONTEXT (messages array):"
            echo "$HISTORY_JSON" | jq .
        fi

        
        local PAYLOAD
        PAYLOAD=$(jq -n --arg model "$MODEL" --argjson msgs "$HISTORY_JSON" --argjson stream "$STREAM_VALUE" \
            '{model:$model,messages:$msgs,stream:$stream}')

        [ "$HTTP_DUMP_REQ" = true ] && { echo ">>> HTTP REQUEST:"; echo "$PAYLOAD" | jq .; }
        echo "Consulting The Guru ($MODEL)..."

        local RESPONSE RAW_RESPONSE
        if [ "$STREAM_VALUE" = true ]; then
            RESPONSE=""
            while IFS= read -r line; do
                [ "$HTTP_DUMP_RESP" = true ] && { echo "<<< HTTP STREAM:"; echo "$line" | jq .; }
                local chunk done_flag
                chunk=$(echo "$line" | jq -r '.message.content? // empty')
                done_flag=$(echo "$line" | jq -r '.done? // empty')
                [ -n "$chunk" ] && { echo -n "$chunk"; RESPONSE+="$chunk"; }
                [ "$done_flag" = "true" ] && break
            done < <(curl --no-buffer -s -X POST "http://$OAILIKE_HOST:$OAILIKE_PORT$OAILIKE_ENDPOINT" \
                $(guruwhip_build_headers) -d "$PAYLOAD")
            echo ""

            if [ "$MARKDOWN_MODE" = true ]; then
                echo "----------------------------------------"
                guruwhip_render_markdown "$RESPONSE"
                echo "----------------------------------------"
                read -rp "Press [Enter] to continue..." _
            fi
        else
            RAW_RESPONSE=$(curl -s -X POST "http://$OAILIKE_HOST:$OAILIKE_PORT$OAILIKE_ENDPOINT" \
                $(guruwhip_build_headers) -d "$PAYLOAD")
            [ "$HTTP_DUMP_RESP" = true ] && { echo "<<< HTTP RESPONSE:"; echo "$RAW_RESPONSE" | jq .; }
            RESPONSE=$(echo "$RAW_RESPONSE" | jq -r '.message.content // empty')

            if [ "$MARKDOWN_MODE" = true ]; then
                clear
                echo "The Guru ($MODEL) says:"
                echo "----------------------------------------"
                guruwhip_render_markdown "$RESPONSE"
                echo "----------------------------------------"
                read -rp "Press [Enter] to continue..." _
            else
                guruwhip_paginate_response "$RESPONSE"
            fi
        fi

        RESPONSE=$(guruwhip_normalize_response "$RESPONSE")


        sqlite3 "$DB_PATH" "INSERT INTO messages (chat_id,role,content)
            VALUES ($CHAT_ID,'assistant','$(echo "$RESPONSE" | sed "s/'/''/g")');"

        whiptail --yesno "Ask another question to The Guru ($MODEL)?" 10 70 || break
    done
}


guruwhip_meditate_mode() {
    local PROMPT RESPONSE RAW_RESPONSE PAYLOAD

    PROMPT=$(whiptail --inputbox "Ask The Guru for a meditation theme (e.g. 'avarice', 'patience', 'impermanence'):" 14 100 "" 3>&1 1>&2 2>&3)
    [ $? -ne 0 ] && return

  
    local MEDITATION_PROMPT="Offer a short reflective meditation on the theme in the style of a Guru Meditation from : $PROMPT. 
Respond as a wise guru, using calm and poetic language. Keep it under 10 sentences."
    local HISTORY_JSON
    HISTORY_JSON=$(jq -n --arg role "user" --arg content "$MEDITATION_PROMPT" '[{"role":$role,"content":$content}]')

    PAYLOAD=$(jq -n --arg model "$MODEL" --argjson msgs "$HISTORY_JSON" --argjson stream "$STREAM_VALUE" \
        '{model:$model,messages:$msgs,stream:$stream}')

    echo "Consulting The Guru ($MODEL) for meditation..."
    RAW_RESPONSE=$(curl -s -X POST "http://$OAILIKE_HOST:$OAILIKE_PORT$OAILIKE_ENDPOINT" \
        $(guruwhip_build_headers) -d "$PAYLOAD")

    RESPONSE=$(echo "$RAW_RESPONSE" | jq -r '.message.content // empty')
    


    if [ "$MARKDOWN_MODE" = true ]; then
        clear
        echo "The Guru ($MODEL) offers this meditation:"
        echo "----------------------------------------"
        guruwhip_render_markdown "$RESPONSE"
        echo "----------------------------------------"
        read -rp "Press [Enter] to continue..." _
    else
        guruwhip_paginate_response "$RESPONSE"
    fi



}

guruwhip_speak_text() {
    local text="$1"
    # Normalize newlines, remove carriage returns, and strip markdown asterisks
    text=$(echo "$text" | tr -d '\r' | tr '\n' ' ' | sed 's/\*//g')

    # Kill any existing speech process before starting a new one
    if [[ -n "${SPEAK_PID:-}" ]] && kill -0 "$SPEAK_PID" 2>/dev/null; then
        kill "$SPEAK_PID" 2>/dev/null
    fi

    if command -v say >/dev/null 2>&1; then
        say "$text" >/dev/null 2>&1 &
    elif command -v espeak >/dev/null 2>&1; then
        espeak "$text" >/dev/null 2>&1 &
    elif command -v spd-say >/dev/null 2>&1; then
        spd-say -w "$text" >/dev/null 2>&1 &
    elif command -v flite >/dev/null 2>&1; then
        flite -t "$text" >/dev/null 2>&1 &
    else
        echo "[speak] No text-to-speech engine found." >&2
        return
    fi
    SPEAK_PID=$!
}


guruwhip_manage_system_prompts() {
    local selected_prompt=""
    while true; do
        local CHOICE
        CHOICE=$(whiptail --title "System Prompt Manager" --menu "Choose an action:" 20 70 10 \
            "select" "Choose active system prompt" \
            "add" "Create a new system prompt" \
            "list" "View all system prompts" \
            "delete" "Remove a system prompt" \
            "clear" "Unset current system prompt" \
            "back" "Return to main menu" 3>&1 1>&2 2>&3) || break

        case "$CHOICE" in
            add)
                local name content
                name=$(whiptail --inputbox "Prompt name:" 10 60 "" 3>&1 1>&2 2>&3) || continue
                content=$(whiptail --inputbox "Prompt content:" 14 80 "" 3>&1 1>&2 2>&3) || continue
                sqlite3 "$DB_PATH" "INSERT OR REPLACE INTO system_prompts (name, content) VALUES ('$(echo "$name" | sed "s/'/''/g")','$(echo "$content" | sed "s/'/''/g")');"
                ;;
            list)
                local prompts
                prompts=$(sqlite3 "$DB_PATH" "SELECT name || ': ' || substr(content,1,60) || '...' FROM system_prompts;")
                #whiptail --msgbox "${prompts:-No prompts found.}" 20 80
                ;;
            select)
                local items=()
                while IFS="|" read -r name content; do
                    items+=("$name" "$(echo "$content" | cut -c1-60)")
                done < <(sqlite3 -separator "|" "$DB_PATH" "SELECT name,content FROM system_prompts;")
                [[ ${#items[@]} -eq 0 ]] && { whiptail --msgbox "No system prompts found." 8 40; continue; }
                local sel
                sel=$(whiptail --title "Select System Prompt" --menu "Choose a system prompt:" 20 80 10 "${items[@]}" 3>&1 1>&2 2>&3) || continue
                selected_prompt=$(sqlite3 "$DB_PATH" "SELECT content FROM system_prompts WHERE name='$sel';")
                #whiptail --msgbox "System prompt set:\n\n$selected_prompt" 15 80
                ;;
            delete)
                local names sel
                names=$(sqlite3 "$DB_PATH" "SELECT name FROM system_prompts;")
                [[ -z "$names" ]] && { whiptail --msgbox "No system prompts to delete." 8 40; continue; }
                sel=$(whiptail --menu "Delete which prompt?" 20 70 10 $(for n in $names; do echo "$n" ""; done) 3>&1 1>&2 2>&3) || continue
                sqlite3 "$DB_PATH" "DELETE FROM system_prompts WHERE name='$sel';"
                ;;
            clear)
                selected_prompt=""
                whiptail --msgbox "System prompt cleared." 8 40
                ;;
            back) break ;;
        esac
    done

    # Return selected prompt
    echo "THIS IS THE SYSTEM MESSAGE:: $selected_prompt ::THAT WAS THE SYSTEM MESSAGE"
}


    # --- Main Menu ---
    while true; do
        local CHOICE
        if [ "$SPEAK_MODE" = true ]; then
            guruwhip_speak_text "ummmmmmmmmmmmmmmm"
        fi

        CHOICE=$(whiptail --title "$guru_NAME" --menu "Choose:" 20 76 10 \
            "new" "Start a new guru chat" \
            "resume" "Resume a saved chat" \
            "recite" "Review and page through a past chat" \
            "branch" "Fork an existing chat" \
            "rename" "Rename a chat" \
            "delete" "Delete a chat" \
            "model" "Pick a model" \
            "meditate" "Guru Meditation" \
            "system" "Set or manage system prompts" \
            "exit" "Exit" 3>&1 1>&2 2>&3)
        case "$CHOICE" in
            new)

                guruwhip_new_chat
                ;;
            resume)

                guruwhip_resume_chat
                ;;
            recite)
                guruwhip_recite_chat
                ;;
            branch)
                guruwhip_branch_chat
                ;;
            rename)
                guruwhip_rename_chat
                ;;
            delete)
                guruwhip_delete_chat
                ;;
            model)
                guruwhip_pick_model
                ;;
            meditate)

                guruwhip_meditate_mode
                ;;
system)
    local new_prompt
    # Capture *all* output including any whiptail noise
    new_prompt=$(guruwhip_manage_system_prompts)


    SYSTEM_PROMPT=$(echo "$new_prompt" | sed -n 's/^.*THIS IS THE SYSTEM MESSAGE::\(.*\)::THAT WAS THE SYSTEM MESSAGE.*$/\1/p')

    # Trim whitespace just in case
    SYSTEM_PROMPT=$(echo "$SYSTEM_PROMPT" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')

    ;;

            exit|"")
                break
                ;;
        esac

    done
}

# Run if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    guruwhip "$@"
fi

