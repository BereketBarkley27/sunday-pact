// Shows who sent an invite and hands its code to the app.
const code = location.pathname.match(/^\/join\/([\w-]+)$/)?.[1];
const at = (id) => document.getElementById(id);
if (code) {
  fetch("/api/invite/" + code).then(async (r) => {
    if (!r.ok) { at("title").textContent = "This invite link doesn’t work"; at("text").textContent = "Ask your friend for a new one."; return; }
    const { group, names } = await r.json();
    at("title").textContent = "Join " + group;
    at("text").textContent = names.join(", ") + (names.length === 1 ? " is in." : " are in.");
    at("open").href = "sundaypact://join/" + code;
    at("open").hidden = at("help").hidden = false;
  });
}
