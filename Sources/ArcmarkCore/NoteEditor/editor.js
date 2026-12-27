(function () {
  "use strict";

  const isChinese = document.documentElement.lang.startsWith("zh");
  const tr = (chinese, english) => (isChinese ? chinese : english);
  if (isChinese) {
    document.querySelectorAll("[data-zh]").forEach((el) => { el.textContent = el.dataset.zh; });
    document.querySelectorAll("[data-zh-placeholder]").forEach((el) => { el.dataset.placeholder = el.dataset.zhPlaceholder; });
  }

  const params = new URLSearchParams(window.location.search);
  const noteId = params.get("id");

  const editor = document.getElementById("editor");
  const previewPane = document.getElementById("pane-preview");
  const editPane = document.getElementById("pane-edit");
  const tabEdit = document.getElementById("tab-edit");
  const tabPreview = document.getElementById("tab-preview");
  const statusEl = document.getElementById("status");
  const titleEl = document.getElementById("note-title");

  // Whether something typed here has not been saved yet.
  let unsaved = false;
  let saveTimer = null;
  let lastSavedAt = null;
  let savedTickerTimer = null;
  let serverTitle = "";
  let noteDeleted = false;
  let serverDisconnected = false;

  // Reads/writes against the contenteditable node go through these two
  // helpers so future iterations can layer syntax-aware visual styling
  // on top without touching the rest of the editor.
  function getContent() {
    return editor.innerText;
  }

  function setContent(value) {
    editor.textContent = value;
    refreshEmptyState();
  }

  // Browsers may leave a stray <br> or trailing newline inside a
  // contenteditable after the user deletes all text, so normalize before
  // deciding whether to show the placeholder.
  function refreshEmptyState() {
    const isEmpty = editor.innerText.replace(/\n+$/, "") === "";
    editor.classList.toggle("is-empty", isEmpty);
  }

  function setStatus(text) {
    statusEl.textContent = text;
  }

  function extractTitleFromContent(text) {
    const match = text.match(/^[ \t]*#[ \t]+(.+?)[ \t]*$/m);
    return match ? match[1].trim() : "";
  }

  function refreshTitle() {
    const fromContent = extractTitleFromContent(getContent());
    const resolved = fromContent || serverTitle || tr("未命名", "Untitled");
    titleEl.textContent = resolved;
    document.title = `${resolved} — Markway`;
  }

  function updateSavedTicker() {
    if (!lastSavedAt) return;
    const seconds = Math.max(0, Math.round((Date.now() - lastSavedAt) / 1000));
    if (seconds < 5) {
      setStatus(tr("已儲存", "Saved"));
    } else if (seconds < 60) {
      setStatus(tr(`已儲存 · ${seconds} 秒前`, `Saved · ${seconds}s ago`));
    } else {
      const minutes = Math.round(seconds / 60);
      setStatus(tr(`已儲存 · ${minutes} 分鐘前`, `Saved · ${minutes} min ago`));
    }
  }

  function scheduleSavedTicker() {
    if (savedTickerTimer) clearInterval(savedTickerTimer);
    savedTickerTimer = setInterval(updateSavedTicker, 5000);
  }

  function stopSavedTicker() {
    if (savedTickerTimer) {
      clearInterval(savedTickerTimer);
      savedTickerTimer = null;
    }
  }

  function enterDeletedState() {
    if (noteDeleted) return;
    noteDeleted = true;
    stopSavedTicker();
    if (saveTimer) {
      clearTimeout(saveTimer);
      saveTimer = null;
    }
    document.body.classList.add("note-deleted");
    editor.setAttribute("contenteditable", "false");

    const main = document.querySelector("main.content");
    if (main) {
      main.innerHTML = "";
      const card = document.createElement("div");
      card.className = "empty-state";
      const heading = document.createElement("h2");
      heading.textContent = tr("筆記已不存在", "This note no longer exists");
      const blurb = document.createElement("p");
      blurb.textContent = tr("這則筆記已在 Markway 中刪除，可以關閉這個分頁。", "It was deleted in Markway. You can close this tab.");
      card.appendChild(heading);
      card.appendChild(blurb);
      main.appendChild(card);
    }
    setStatus(tr("已刪除", "Deleted"));
    document.title = tr("筆記已刪除 — Markway", "Note deleted — Markway");
  }

  function enterDisconnectedState() {
    if (serverDisconnected) return;
    serverDisconnected = true;
    stopSavedTicker();
    if (saveTimer) {
      clearTimeout(saveTimer);
      saveTimer = null;
    }
    document.body.classList.add("server-disconnected");
    editor.setAttribute("contenteditable", "false");

    const main = document.querySelector("main.content");
    if (main) {
      main.innerHTML = "";
      const card = document.createElement("div");
      card.className = "empty-state";
      const heading = document.createElement("h2");
      heading.textContent = tr("編輯器已中斷連線", "The editor is disconnected");
      const blurb = document.createElement("p");
      blurb.textContent = tr("Markway 已重新啟動，這個分頁無法再連到編輯器。請從 Markway 重新開啟這則筆記。", "Markway was restarted, so this tab can no longer reach the editor. Open the note again from Markway.");
      card.appendChild(heading);
      card.appendChild(blurb);
      main.appendChild(card);
    }
    setStatus(tr("已中斷連線", "Disconnected"));
    document.title = tr("已中斷連線 — Markway", "Disconnected — Markway");
  }

  async function loadNote() {
    if (!noteId) {
      setStatus(tr("缺少筆記編號", "Missing note ID"));
      return;
    }
    try {
      const response = await fetch(`/api/notes/${noteId}`, {
        cache: "no-store"
      });
      if (response.status === 404) {
        enterDeletedState();
        return;
      }
      if (!response.ok) {
        setStatus(tr(`載入失敗 (${response.status})`, `Could not load (${response.status})`));
        return;
      }
      const data = await response.json();
      setContent(data.content || "");
      serverTitle = data.title || "";
      refreshTitle();
      lastSavedAt = Date.now();
      setStatus(tr("已儲存", "Saved"));
      scheduleSavedTicker();
    } catch (err) {
      enterDisconnectedState();
    }
  }

  async function saveNote() {
    if (!noteId || noteDeleted || serverDisconnected) return;
    setStatus(tr("儲存中…", "Saving…"));
    const content = getContent();
    try {
      const response = await fetch(`/api/notes/${noteId}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ content }),
        cache: "no-store"
      });
      if (response.status === 404) {
        enterDeletedState();
        return;
      }
      if (!response.ok) {
        stopSavedTicker();
        setStatus(tr(`儲存失敗 (${response.status})`, `Could not save (${response.status})`));
        return;
      }
      if (content === getContent()) unsaved = false;
      lastSavedAt = Date.now();
      setStatus(tr("已儲存", "Saved"));
      scheduleSavedTicker();
    } catch (err) {
      enterDisconnectedState();
    }
  }

  // Another Mac may have changed the note. Without this, typing here would save the old text over it.
  async function refreshIfIdle() {
    if (!noteId || noteDeleted || serverDisconnected || unsaved || document.hidden) return;
    try {
      const response = await fetch(`/api/notes/${noteId}`, { cache: "no-store" });
      if (!response.ok) return;
      const data = await response.json();
      if (unsaved || (data.content || "") === getContent()) return;
      setContent(data.content || "");
      serverTitle = data.title || "";
      refreshTitle();
      if (!previewPane.hidden) showPreview();
    } catch (err) {
      // The next save shows that the editor is disconnected.
    }
  }

  function scheduleSave() {
    if (noteDeleted || serverDisconnected) return;
    unsaved = true;
    if (saveTimer) clearTimeout(saveTimer);
    setStatus(tr("編輯中…", "Editing…"));
    saveTimer = setTimeout(saveNote, 500);
  }

  function showEdit() {
    editPane.hidden = false;
    previewPane.hidden = true;
    tabEdit.classList.add("active");
    tabPreview.classList.remove("active");
    tabEdit.setAttribute("aria-selected", "true");
    tabPreview.setAttribute("aria-selected", "false");
  }

  function showPreview() {
    const rendered = window.marked && window.DOMPurify
      ? window.DOMPurify.sanitize(window.marked.parse(getContent()))
      : "";
    previewPane.innerHTML = rendered;
    editPane.hidden = true;
    previewPane.hidden = false;
    tabEdit.classList.remove("active");
    tabPreview.classList.add("active");
    tabEdit.setAttribute("aria-selected", "false");
    tabPreview.setAttribute("aria-selected", "true");
  }

  // Belt-and-braces: even though contenteditable="plaintext-only" tells
  // Safari/Chrome to ignore rich content, we force pastes through plain
  // text so any future user paste from a rich source stays as markdown.
  editor.addEventListener("paste", function (event) {
    event.preventDefault();
    const text = (event.clipboardData || window.clipboardData).getData("text/plain");
    const selection = window.getSelection();
    if (!selection || selection.rangeCount === 0) return;
    const range = selection.getRangeAt(0);
    range.deleteContents();
    range.insertNode(document.createTextNode(text));
    range.collapse(false);
    selection.removeAllRanges();
    selection.addRange(range);
    refreshEmptyState();
    scheduleSave();
  });

  editor.addEventListener("input", function () {
    refreshEmptyState();
    refreshTitle();
    scheduleSave();
  });

  tabEdit.addEventListener("click", showEdit);
  tabPreview.addEventListener("click", showPreview);

  // Render shortcut hints in the tab buttons. macOS users see ⌘, others Ctrl.
  const isMac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent || "");
  const modifierLabel = isMac ? "⌘" : "Ctrl+";
  document.querySelectorAll(".shortcut").forEach(function (el) {
    el.textContent = modifierLabel + el.dataset.key;
  });

  // Cmd+E (macOS) / Ctrl+E (Windows/Linux) → Edit, Cmd/Ctrl+L → Preview.
  document.addEventListener("keydown", function (event) {
    if (!(event.metaKey || event.ctrlKey)) return;
    if (event.shiftKey || event.altKey) return;
    const key = event.key.toLowerCase();
    if (key === "e") {
      event.preventDefault();
      showEdit();
      editor.focus();
    } else if (key === "l") {
      event.preventDefault();
      showPreview();
    }
  });

  loadNote();
  window.addEventListener("focus", refreshIfIdle);
  setInterval(refreshIfIdle, 5000);
})();
