const pages = [...document.querySelectorAll(".page")];
const nav = document.getElementById("mainNav");
const menuToggle = document.getElementById("menuToggle");
const toast = document.getElementById("toast");

function showToast(message) {
  toast.textContent = message;
  toast.classList.add("show");
  window.clearTimeout(showToast.timer);
  showToast.timer = window.setTimeout(() => toast.classList.remove("show"), 3200);
}

function navigate(pageId) {
  const target = document.getElementById(pageId);
  if (!target) return;
  pages.forEach(page => page.classList.toggle("active", page.id === pageId));
  document.querySelectorAll("[data-page]").forEach(control => {
    control.classList.toggle("active", control.classList.contains("nav-link") && control.dataset.page === pageId);
  });
  nav.classList.remove("open");
  menuToggle.setAttribute("aria-expanded", "false");
  window.scrollTo({ top: 0, behavior: "smooth" });
}

document.addEventListener("click", event => {
  const control = event.target.closest("[data-page]");
  if (!control) return;
  event.preventDefault();
  navigate(control.dataset.page);
});

menuToggle.addEventListener("click", () => {
  const open = nav.classList.toggle("open");
  menuToggle.setAttribute("aria-expanded", String(open));
});

document.getElementById("signupForm").addEventListener("submit", event => {
  event.preventDefault();
  showToast("Preview only: secure sign-up will be enabled after authentication is connected.");
});

document.getElementById("loginForm").addEventListener("submit", event => {
  event.preventDefault();
  showToast("Preview only: login is not connected yet.");
});

document.getElementById("year").textContent = new Date().getFullYear();

if ("serviceWorker" in navigator && location.protocol.startsWith("http")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./service-worker.js").catch(() => {});
  });
}
