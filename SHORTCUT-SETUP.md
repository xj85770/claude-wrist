# Apple Shortcut Setup — Claude Wrist

Build a Shortcut on your iPhone that lets you dictate a question on Apple Watch,
send it to your Mac, and hear the reply spoken back.

**Before you start — two values to have ready:**

- Your Mac's LAN IP address. On your Mac, run:
  ```
  ipconfig getifaddr en0
  ```
  It will print something like `192.168.1.42`. Write it down.

- Your bearer token. On your Mac, run:
  ```
  cat /Users/kingme/code/claude-wrist/.token
  ```
  This prints a 64-character hex string. Copy it.

---

## Phase 1 — Create the Shortcut

### Step 1 — Open Shortcuts

1. On your iPhone, tap the **Shortcuts** app (orange icon with two interlocking loops).
2. Tap the **+** button in the top-right corner to create a new Shortcut.
3. Tap **Add Action** to open the action browser.

---

## Phase 2 — Add Action 1: Dictate Text

### Step 2 — Search for Dictate Text

1. In the action search bar at the top, type `Dictate`.
2. Tap **Dictate Text** from the results list (it has a microphone icon).

### Step 3 — Configure Dictate Text

1. The action block appears. Tap it to expand options.
2. **Language:** leave as **Default**.
3. **Stop Listening:** tap the current value and select **After Pause**.
4. Leave all other settings at their defaults.

---

## Phase 3 — Add Action 2: Get Contents of URL

### Step 4 — Add the URL action

1. Tap **+** below the Dictate Text block, or swipe up on the action panel.
2. In the search bar type `Get Contents`.
3. Tap **Get Contents of URL**.

### Step 5 — Set the URL

1. Tap the URL field in the action block.
2. Clear any placeholder text and type:
   ```
   http://<KINGME_LAN_IP>:7861/ask
   ```
   Replace `<KINGME_LAN_IP>` with the IP you noted in Phase 1, for example:
   ```
   http://192.168.1.42:7861/ask
   ```

### Step 6 — Set the HTTP Method to POST

1. Tap **Method** (shows GET by default).
2. Select **POST**.

### Step 7 — Add Headers

1. Tap **Headers** to expand that section. Tap **Add new header** (or the + next to Headers).
2. **Header 1:**
   - Key field: `Authorization`
   - Value field: `Bearer <TOKEN>`
     (Replace `<TOKEN>` with the 64-character hex string from your `.token` file.)
     Example format — do NOT use this value, it is fake:
     ```
     Bearer a3f1c92e4b7d0e5f8a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d2e3f4
     ```
3. Tap **Add new header** again.
4. **Header 2:**
   - Key field: `Content-Type`
   - Value field: `application/json`

### Step 8 — Set Request Body to JSON

1. Tap **Request Body** and select **JSON**.
2. A key-value editor appears. Tap **Add new field**.
3. **Field:**
   - Key: `prompt`
   - Value: tap the value area, then tap the **magic variable icon** (looks like a small stack of rectangles or a variable symbol, usually blue). Select **Dictated Text** from the list.

   This links the prompt field to whatever you dictated in Action 1.

---

## Phase 4 — Add Action 3: Get Dictionary Value

### Step 9 — Add Get Dictionary Value

1. Tap **+** below the Get Contents of URL block.
2. Search for `Get Dictionary`.
3. Tap **Get Dictionary Value**.

### Step 10 — Configure Get Dictionary Value

1. **Get:** confirm it says **Value** (default).
2. **Key:** tap the key field and type `reply`.
3. **Dictionary:** tap the dictionary field, tap the magic variable icon, and select **Contents of URL** from the list.

---

## Phase 5 — Add Action 4: Speak Text

### Step 11 — Add Speak Text

1. Tap **+** below the Get Dictionary Value block.
2. Search for `Speak Text`.
3. Tap **Speak Text**.

### Step 12 — Configure Speak Text

1. **Text:** tap the text input field, tap the magic variable icon, and select **Dictionary Value** from the list.
2. Tap the action block to reveal sliders.
3. **Rate:** drag to **50%**.
4. **Pitch:** drag to **50%**.
5. Leave **Wait Until Finished** toggled ON so the Watch waits for speech to finish.

---

## Phase 6 — Name and Enable on Apple Watch

### Step 13 — Name the Shortcut

1. Tap the title field at the top (may say "New Shortcut") and type a name, for example: `Claude Wrist`.
2. Tap **Done** on the keyboard.

### Step 14 — Enable Show on Apple Watch

1. Tap the **(i)** icon (info / settings) near the top of the Shortcut editor.
2. Find the toggle **Show on Apple Watch**.
3. Toggle it **ON** (green).
4. Tap **Done** to close the info panel.
5. Tap **Done** again to save and exit the editor.

---

## Phase 7 — Test from Apple Watch

### Step 15 — Run from Watch

1. Raise your Apple Watch wrist.
2. Press the Digital Crown to go to the watch face.
3. Open the **Shortcuts** app on the watch (grid of squares icon), or use the Siri watch face.
4. Tap **Claude Wrist**.
5. Dictate your question. Pause to let the Shortcut detect silence.
6. The Watch sends the request to your Mac and speaks the reply.

---

## Fresh Session Variant

Sometimes you want to start a brand-new Claude conversation instead of continuing
the existing one. This variant adds a `new_session` flag to the request body.

### How to create the Fresh Session variant

1. In Shortcuts on iPhone, long-press **Claude Wrist** and tap **Duplicate**.
2. Rename the duplicate to **Claude Wrist – Fresh**.
3. Open the duplicate and tap the **Get Contents of URL** action block.
4. Under **Request Body → JSON**, tap **Add new field**.
5. **New field:**
   - Key: `new_session`
   - Value type: tap the value area and switch to **Boolean**, then set it to **true**.
6. Tap **Done** on the keyboard.
7. Tap the **(i)** icon and confirm **Show on Apple Watch** is still ON.
8. Tap **Done** to save.

Use **Claude Wrist – Fresh** whenever you want the server to discard the prior
conversation context and answer with a clean slate.

---

## Troubleshooting

### 1 — Watch or Mac not on the same Wi-Fi network

**Symptom:** request times out immediately or never connects.

**Cause:** Apple Watch on cellular, or Mac on a different network segment. The
URL `http://<KINGME_LAN_IP>:7861/ask` is a LAN address — it is unreachable from
cellular or a guest network.

**Fix:** ensure both iPhone/Watch and Mac are on the same Wi-Fi network. Toggle
Wi-Fi off and on on the iPhone if needed. Cellular fallback will not work for
local server addresses.

---

### 2 — 401 Unauthorized

**Symptom:** the Shortcut returns an error or the spoken reply says something
about unauthorized.

**Cause:** the `Authorization` header value does not match the token stored in:
```
/Users/kingme/code/claude-wrist/.token
```

**Fix:** on your Mac, run:
```
cat /Users/kingme/code/claude-wrist/.token
```
Copy the full 64-character string. In the Shortcut, open **Get Contents of URL**
→ **Headers** → **Authorization** and re-paste the value as:
```
Bearer <exact-64-char-token>
```
Ensure there is exactly one space between `Bearer` and the token, and no trailing
spaces or newline characters.

---

### 3 — Connection Refused

**Symptom:** immediate error, often "Could not connect to server" or similar.

**Cause:** the claude-wrist server is not running on your Mac.

**Fix:** on your Mac, check whether the LaunchAgent is loaded and running:
```
launchctl list | grep claude-wrist
```
If it appears with a non-zero exit code, or does not appear at all, reload it:
```
launchctl load ~/Library/LaunchAgents/com.kingme.claude-wrist.plist
```
Then verify the port is listening:
```
lsof -i :7861
```
If nothing appears, check the server logs for startup errors.

---

### 4 — Request Times Out

**Symptom:** the Shortcut hangs for a long time (over 2 minutes) then fails.

**Cause:** Claude took longer than the server's timeout allows to generate a reply.

**Fix:** increase the `CLAUDE_TIMEOUT_S` environment variable in your plist file:
```
/Users/kingme/code/claude-wrist/com.kingme.claude-wrist.plist
```
Find or add the `CLAUDE_TIMEOUT_S` key under `EnvironmentVariables` and raise the
value (e.g., from `120` to `240`). Reload the LaunchAgent after editing:
```
launchctl unload ~/Library/LaunchAgents/com.kingme.claude-wrist.plist
launchctl load ~/Library/LaunchAgents/com.kingme.claude-wrist.plist
```

---

### 5 — Silent Reply (No Speech)

**Symptom:** the Shortcut runs and appears to finish, but no voice is heard.

**Two possible causes:**

**A — Magic variable not linked correctly:**
Open the Shortcut and tap the **Speak Text** action. Confirm the text input shows
**Dictionary Value** (the magic variable chip), not a literal text string. If it
shows plain text or is empty, tap the field, clear it, tap the magic variable icon,
and re-select **Dictionary Value**.

Also confirm the **Get Dictionary Value** action's Dictionary field shows
**Contents of URL** (not empty).

**B — Apple Watch silent mode is on:**
On Apple Watch, swipe up from the bottom of the watch face to open Control Center.
Check whether the silent mode bell icon (with a line through it) is active. Tap it
to disable silent mode. The Speak Text action respects the Watch's mute setting.
