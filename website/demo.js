// The demo at the top: a workspace decides which browser and account a bookmark opens with.
const demo = document.querySelector(".demo");
const bookmarks = [...demo.querySelectorAll("[data-url]")];
const calendar = demo.querySelector('[data-url="calendar.google.com"]');

function open(bookmark) {
  bookmarks.forEach((other) => other.classList.toggle("on", other === bookmark));
  document.getElementById("address").textContent = bookmark.dataset.url;
  document.getElementById("opened").textContent = bookmark.lastChild.textContent;
  demo.classList.remove("go");
  void demo.offsetWidth; // Restarts the animation.
  demo.classList.add("go");
}

demo.addEventListener("click", ({ target }) => {
  const button = target.closest("button");
  if (!button) return;
  if (button.dataset.url) return open(button);
  document.body.dataset.workspace = button.dataset.choose;
  demo.querySelectorAll("[data-choose]").forEach((other) => other.setAttribute("aria-pressed", other === button));
  // A bookmark of the other workspace is no longer listed.
  const current = bookmarks.find((bookmark) => bookmark.classList.contains("on"));
  open(current?.offsetParent ? current : calendar);
});
calendar.classList.add("on");
