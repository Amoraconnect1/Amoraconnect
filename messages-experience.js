/* Small Messages controls that reuse Amora's existing liked-member highlights. */
(() => {
  const strip = document.getElementById("likedMembersHighlights");
  if (!strip) return;
  const refresh = () => {
    let rail = strip.querySelector(".liked-highlights-rail");
    if (!rail) {
      strip.replaceChildren();
      const heading = document.createElement("div");
      heading.className = "liked-highlights-heading";
      heading.textContent = "People you liked";
      rail = document.createElement("div");
      rail.className = "liked-highlights-rail";
      strip.append(heading,rail);
    }
    if (rail.querySelector(".amora-own-note-card")) return;
    const card = document.createElement("button");
    card.type = "button";
    card.className = "liked-highlight-card amora-own-note-card";
    card.style.cssText = "border:0;background:transparent;padding:0;cursor:pointer;font:inherit";
    const avatar = document.createElement("span");
    avatar.className = "liked-highlight-avatar amora-own-note-avatar";
    avatar.textContent = "+";
    const label = document.createElement("strong");
    label.textContent = "Your note";
    card.append(avatar,label);
    card.addEventListener("click", () => {
      const previous = (() => { try { return localStorage.getItem("amoraLocalMessageNote") || ""; } catch { return ""; } })();
      const value = window.prompt("Add a short personal note (saved on this device only):", previous);
      if (value === null) return;
      try {
        if (value.trim()) localStorage.setItem("amoraLocalMessageNote", value.trim().slice(0,60));
        else localStorage.removeItem("amoraLocalMessageNote");
      } catch {}
      avatar.textContent = value.trim() ? "✓" : "+";
      card.title = value.trim() || "Add your note";
    });
    rail.prepend(card);
    strip.hidden = false;
  };
  new MutationObserver(refresh).observe(strip,{childList:true,subtree:true});
  refresh();
  document.getElementById("messagesSearchButton")?.addEventListener("click", () => {
    const search = document.getElementById("conversationSearch");
    search?.focus();
    search?.scrollIntoView({behavior:"smooth",block:"center"});
  });
})();
