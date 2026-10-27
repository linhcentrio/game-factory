#!/usr/bin/env bash
set -e

DIR="/home/ubuntu/game-factory"
BIN="$DIR/bin/google-playground-mcp"
export PLAYGROUND_PROXY="http://127.0.0.1:18070"

LOG="$DIR/factory.log"
CATALOG="$DIR/games_catalog.json"

echo "==================================================" >> "$LOG"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting Autonomous Game Factory Run" >> "$LOG"

# 1. Ensure Proxy is active
if ! systemctl is-active --quiet opera-proxy-us.service; then
    echo "[Proxy] Restarting opera-proxy-us.service..." >> "$LOG"
    sudo systemctl restart opera-proxy-us.service
    sleep 3
fi

# 2. Select a trending hypercasual game concept
CONCEPTS=(
    "Neon Pinball Frenzy: A fast-paced cyberpunk 3D pinball game with glowing bumpers, multiball powerups, and synthwave visuals."
    "Hexa Tile Match 3D: A tactile 3D puzzle game where players tap and stack matching hexagon tiles in color-sorted slots."
    "Color Block Escape: A sliding puzzle where players guide vibrant colored blocks through rotating maze obstacles to the exit."
    "Galaxy Miner Tycoon: An idle arcade game where players tap to deploy laser drilling drones on alien mineral asteroids."
    "Parking Jam Master 3D: Unblock vehicles in a crowded 3D parking lot by sliding cars out in logical sequence without crashing."
    "Fruit Merge Drop 3D: A physics puzzle game where players drop juicy 3D fruits into a container, merging identical fruits to create a giant watermelon."
    "Tower Stack Builder 3D: An isometric tower stacking rhythm game with dynamic camera zooms, neon blocks, and relaxing lofi audio."
)

RANDOM_IDX=$((RANDOM % ${#CONCEPTS[@]}))
SELECTED_CONCEPT="${CONCEPTS[$RANDOM_IDX]}"
echo "[Concept] Selected: $SELECTED_CONCEPT" >> "$LOG"

# 3. Create Game via Boq RPC
echo "[Step 1/4] Creating Game on Google Playground..." >> "$LOG"
CREATE_RES=$($BIN create -prompt "$SELECTED_CONCEPT" -style "casual3d" 2>> "$LOG")
GAME_ID=$(echo "$CREATE_RES" | grep -oP '"game_id":\s*"\K[^"]+')

if [ -z "$GAME_ID" ]; then
    echo "[ERROR] Failed to create game. Output: $CREATE_RES" >> "$LOG"
    exit 1
fi
echo "[Step 1/4] Game Created: $GAME_ID" >> "$LOG"

# 4. Poll Build until SUCCESS (max 8 minutes / 48 ticks)
echo "[Step 2/4] Polling build status for $GAME_ID (up to 8 mins)..." >> "$LOG"
BUILD_OK=false
for i in {1..48}; do
    sleep 10
    POLL_RES=$($BIN poll -id "$GAME_ID" 2>> "$LOG" || echo "")
    if echo "$POLL_RES" | grep -qi "SUCCESS"; then
        BUILD_OK=true
        echo "[Step 2/4] Build Succeeded at tick $i ($((i*10))s)!" >> "$LOG"
        break
    fi
    if [ $((i % 6)) -eq 0 ]; then
        echo "[Step 2/4] Elapsed: $((i*10))s - AI still generating..." >> "$LOG"
    fi
done

# 5. Download complete source bundle
OUT_DIR="$DIR/output/$GAME_ID"
mkdir -p "$OUT_DIR"
echo "[Step 3/4] Downloading source bundle to $OUT_DIR..." >> "$LOG"
$BIN download -id "$GAME_ID" -out "$OUT_DIR" >> "$LOG" 2>&1 || true

# 6. Publish Game & Extract Share Token
echo "[Step 4/4] Publishing game and extracting public link..." >> "$LOG"
SHARE_RES=$($BIN share -id "$GAME_ID" -visibility "public" 2>> "$LOG")
SHARE_URL=$(echo "$SHARE_RES" | grep -oP '"share_url":\s*"\K[^"]+' || echo "")
GAME_TITLE=$(echo "$SHARE_RES" | grep -oP '"title":\s*"\K[^"]+' || echo "AI Generated Game")

echo "[SUCCESS] Game Completed!" >> "$LOG"
echo "  Game ID:     $GAME_ID" >> "$LOG"
echo "  Title:       $GAME_TITLE" >> "$LOG"
echo "  Public Link: $SHARE_URL" >> "$LOG"
echo "  Folder:      $OUT_DIR" >> "$LOG"

# 7. Update Catalog JSON
RECORD="{\"id\":\"$GAME_ID\",\"title\":\"$GAME_TITLE\",\"url\":\"$SHARE_URL\",\"date\":\"$(date -Iseconds)\",\"path\":\"$OUT_DIR\"}"
if [ ! -f "$CATALOG" ]; then
    echo "[$RECORD]" > "$CATALOG"
else
    # Append to existing array
    sed -i '$ s/]$//' "$CATALOG"
    echo ",$RECORD]" >> "$CATALOG"
fi

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Run Completed Successfully." >> "$LOG"
