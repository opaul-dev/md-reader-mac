/* MD Reader page logic: render markdown, report headings, track the active one. */
(function () {
  "use strict";

  const content = document.getElementById("content");
  const post = (msg) => {
    try { window.webkit.messageHandlers.bridge.postMessage(msg); } catch (_) {}
  };

  marked.setOptions({ gfm: true, breaks: false });

  let docURL = "";
  let headingEls = [];
  let lastActive = null;
  let lockUntil = 0; // after a jump, keep the clicked heading active while the scroll settles

  // ---------- helpers ----------

  function stripFrontMatter(md) {
    const m = md.match(/^---\r?\n([\s\S]*?)\r?\n(---|\.\.\.)\r?\n?/);
    if (!m) return { body: md, meta: null };
    return { body: md.slice(m[0].length), meta: m[1] };
  }

  function slugify(text, used) {
    let base = text.trim().toLowerCase()
      .replace(/[^\p{L}\p{N}\s_-]/gu, "")
      .replace(/\s/g, "-") || "section";
    let slug = base, n = 1;
    while (used.has(slug)) slug = `${base}-${n++}`;
    used.add(slug);
    return slug;
  }

  function resolve(href) {
    try { return new URL(href, docURL || undefined).href; } catch (_) { return null; }
  }

  // Remove anything that could run code. The page has a strict CSP too; this is belt and braces.
  const BLOCKED_TAGS = ["script", "iframe", "frame", "object", "embed", "applet", "base", "meta", "link", "form"];
  function sanitize(root) {
    root.querySelectorAll(BLOCKED_TAGS.join(",")).forEach((el) => el.remove());
    root.querySelectorAll("*").forEach((el) => {
      for (const attr of Array.from(el.attributes)) {
        const name = attr.name.toLowerCase();
        const value = attr.value.trim().toLowerCase();
        if (name.startsWith("on")) el.removeAttribute(attr.name);
        else if ((name === "href" || name === "src" || name === "xlink:href" || name === "action" || name === "formaction")
                 && value.startsWith("javascript:")) el.removeAttribute(attr.name);
      }
    });
  }

  const ALERTS = { note: "Note", tip: "Tip", important: "Important", warning: "Warning", caution: "Caution" };
  function githubAlerts(root) {
    root.querySelectorAll("blockquote").forEach((bq) => {
      const p = bq.firstElementChild;
      if (!p || p.tagName !== "P") return;
      const m = p.innerHTML.match(/^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(<br>)?\s*/i);
      if (!m) return;
      const kind = m[1].toLowerCase();
      p.innerHTML = p.innerHTML.slice(m[0].length);
      if (!p.innerHTML.trim()) p.remove();
      bq.classList.add("alert", `alert-${kind}`);
      const title = document.createElement("p");
      title.className = "alert-title";
      title.textContent = ALERTS[kind];
      bq.prepend(title);
    });
  }

  function decorateCode(root) {
    root.querySelectorAll("pre > code").forEach((code) => {
      const lang = (code.className.match(/language-([\w+#-]+)/) || [])[1];
      if (lang && window.hljs && hljs.getLanguage(lang)) {
        try { hljs.highlightElement(code); } catch (_) {}
      } else {
        code.classList.add("hljs");
      }
      const pre = code.parentElement;
      const btn = document.createElement("button");
      btn.className = "copy";
      btn.type = "button";
      btn.textContent = "Copy";
      btn.addEventListener("click", () => {
        post({ type: "copy", text: code.innerText });
        btn.textContent = "Copied";
        setTimeout(() => (btn.textContent = "Copy"), 1200);
      });
      pre.appendChild(btn);
    });
  }

  function fixMedia(root) {
    root.querySelectorAll("img[src], video[src], source[src]").forEach((el) => {
      const src = el.getAttribute("src");
      if (!/^[a-z][a-z0-9+.-]*:/i.test(src)) {
        const abs = resolve(src);
        if (abs) el.setAttribute("src", abs);
      }
    });
    root.querySelectorAll("table").forEach((t) => {
      const wrap = document.createElement("div");
      wrap.className = "table-wrap";
      t.replaceWith(wrap);
      wrap.appendChild(t);
    });
  }

  function collectHeadings(root) {
    const used = new Set();
    headingEls = Array.from(root.querySelectorAll("h1, h2, h3, h4, h5, h6"));
    headingEls.forEach((h) => { h.id = slugify(h.textContent, used); });
    const items = headingEls
      .filter((h) => Number(h.tagName[1]) <= 4)
      .map((h) => ({ id: h.id, level: Number(h.tagName[1]), title: h.textContent.trim() }));
    post({ type: "headings", items });
  }

  // ---------- active heading ----------

  function updateActive() {
    if (!headingEls.length || Date.now() < lockUntil) return;
    const offset = 90;
    let current = headingEls[0];
    for (const h of headingEls) {
      if (Number(h.tagName[1]) > 4) continue;
      if (h.getBoundingClientRect().top - offset <= 0) current = h; else break;
    }
    // At the very bottom, highlight the last heading that is visible.
    if (window.scrollY > 0 && window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2) {
      const visible = headingEls.filter((h) => Number(h.tagName[1]) <= 4 && h.getBoundingClientRect().top < window.innerHeight);
      if (visible.length) current = visible[visible.length - 1];
    }
    if (current && current.id !== lastActive) {
      lastActive = current.id;
      post({ type: "active", id: current.id });
    }
  }

  let ticking = false;
  window.addEventListener("scroll", () => {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(() => { ticking = false; updateActive(); });
  }, { passive: true });

  // ---------- links ----------

  document.addEventListener("click", (e) => {
    const a = e.target.closest("a[href]");
    if (!a) return;
    const href = a.getAttribute("href");
    e.preventDefault();
    if (href.startsWith("#")) {
      let id = href.slice(1);
      try { id = decodeURIComponent(id); } catch (_) {} // malformed escapes like "#%E0" must not throw
      reader.scrollToHeading(id);
      return;
    }
    const abs = resolve(href);
    if (abs) post({ type: "link", href: abs, newWindow: e.metaKey });
  });

  // ---------- public API (called from Swift) ----------

  window.reader = {
    render({ markdown, docURL: url, preserveScroll, anchor }) {
      docURL = url || "";
      const y = window.scrollY;
      const { body, meta } = stripFrontMatter((markdown || "").replace(/^\uFEFF/, "")) /* drop BOM, it hides the first heading */;

      const tpl = document.createElement("template"); // inert: nothing loads or runs while we clean it
      tpl.innerHTML = marked.parse(body);
      sanitize(tpl.content);

      content.replaceChildren(tpl.content);
      if (meta) {
        const d = document.createElement("details");
        d.className = "front-matter";
        const s = document.createElement("summary");
        s.textContent = "Front matter";
        const pre = document.createElement("pre");
        pre.textContent = meta;
        d.append(s, pre);
        content.prepend(d);
      }
      if (!body.trim()) {
        // Append, not replace: a front-matter-only file must keep its front matter block.
        const empty = document.createElement("p");
        empty.className = "empty";
        empty.textContent = "This document is empty.";
        content.appendChild(empty);
      }

      githubAlerts(content);
      decorateCode(content);
      fixMedia(content);
      collectHeadings(content);

      lastActive = null;
      if (anchor) this.scrollToHeading(anchor);
      else window.scrollTo(0, preserveScroll ? y : 0);
      updateActive();
    },

    scrollToHeading(id) {
      const el = document.getElementById(id) || document.getElementsByName(id)[0];
      if (!el) return;
      lockUntil = Date.now() + 900;
      if (lastActive !== el.id && /^H[1-4]$/.test(el.tagName)) {
        lastActive = el.id;
        post({ type: "active", id: el.id });
      }
      el.scrollIntoView({ block: "start", behavior: "smooth" });
      el.classList.remove("flash");
      void el.offsetWidth;
      el.classList.add("flash");
    },
  };

  post({ type: "ready" });
})();
