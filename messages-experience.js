/* Amora Messages visual enhancements: story rail uses real matched conversations only. */
(() => {
  const list = document.getElementById("conversationsList");
  const rail = document.getElementById("amoraMessageStories");
  if (!list || !rail) return;

  const createOwnNote = document.getElementById("amoraCreateNote");
  const ownNoteText = document.createElement("small");
  ownNoteText.className = "amora-own-note-text";
  const refreshOwnNote = () => {
    let note = "";
    try { note = localStorage.getItem("amoraLocalMessageNote") || ""; } catch {}
    ownNoteText.textContent = note || "Add a note";
    createOwnNote?.setAttribute("aria-label", note ? "Your note: " + note : "Add your note");
  };
  createOwnNote?.append(ownNoteText);
  createOwnNote?.addEventListener("click", () => {
    const current = (() => { try { return localStorage.getItem("amoraLocalMessageNote") || ""; } catch { return ""; } })();
    const next = window.prompt("Write a short note for this device (max 60 characters):", current);
    if (next === null) return;
    try {
      if (next.trim()) localStorage.setItem("amoraLocalMessageNote", next.trim().slice(0,60));
      else localStorage.removeItem("amoraLocalMessageNote");
    } catch {}
    refreshOwnNote();
  });
  refreshOwnNote();

  const renderStories = () => {
    rail.querySelectorAll(".amora-conversation-story").forEach(node => node.remove());
    list.querySelectorAll(".conversation-button").forEach(button => {
      if (button.hidden) return;
      const name = button.dataset.memberName || button.querySelector("strong")?.textContent || "Amora member";
      const avatar = button.querySelector(".conversation-avatar img");
      const card = document.createElement("button");
      card.type = "button";
      card.className = "amora-story-card amora-conversation-story";
      card.title = "Open conversation with " + name;
      const photo = document.createElement("span");
      photo.className = "amora-story-avatar";
      if (avatar?.src) {
        const img = document.createElement("img");
        img.src = avatar.src; img.alt = ""; img.loading = "lazy";
        photo.append(img);
      } else {
        const initial = document.createElement("span");
        initial.textContent = (name.trim()[0] || "♡").toUpperCase();
        photo.append(initial);
      }
      const label = document.createElement("strong");
      label.textContent = name;
      card.append(photo,label);
      card.addEventListener("click", () => button.click());
      rail.append(card);
    });
  };
  new MutationObserver(renderStories).observe(list,{childList:true,subtree:true});
  renderStories();

  document.getElementById("messagesSearchButton")?.addEventListener("click", () => {
    const search = document.getElementById("conversationSearch");
    search?.focus();
    search?.scrollIntoView({behavior:"smooth",block:"center"});
  });
})();
