// gap-organize-claude: helpers injected into a logged-in https://claude.ai tab.
//
// Paste the whole file into the browser tool's "run JavaScript" action. It defines
// window.gapOrg and returns "gapOrg ready". Everything runs as the logged-in user
// through the same internal endpoints the claude.ai web app calls. These endpoints
// are undocumented and may change: every write is preceded by shape checks, and
// snapshot() returns what restore*() needs to undo a run.
//
// Concepts (as observed in the web app):
// - A conversation belongs to at most one project (field project_uuid).
// - is_starred == true and no section assignment  -> the conversation is "Pinned".
// - is_starred == true and a section assignment   -> it shows inside that sidebar section.
// - is_starred == false                           -> it shows under "Recents".
// - Sidebar sections ("custom groups") live in the per-user setting
//   "ccd/dframe-store" of /api/claude_code/organizations/{org}/user_settings.
(() => {
  const STORE_KEY = 'ccd/dframe-store';
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const json = { 'content-type': 'application/json' };

  let ORG = null;
  async function org() {
    if (ORG) return ORG;
    const m = document.cookie.match(/(?:^|;\s*)lastActiveOrg=([0-9a-f-]{36})/);
    if (m) return (ORG = m[1]);
    const list = await (await fetch('/api/organizations')).json();
    if (!Array.isArray(list) || !list.length) throw new Error('no organization found; is the user logged in?');
    return (ORG = list[0].uuid);
  }

  // fetch with one retry after a pause (the API rejects bursts of requests)
  async function call(url, opts = {}) {
    for (let attempt = 0; attempt < 2; attempt++) {
      const r = await fetch(url, opts);
      if (r.ok) return r;
      if (attempt === 0) await sleep(2000);
      else throw new Error(`${opts.method || 'GET'} ${url} -> ${r.status}`);
    }
  }

  async function listChats() {
    const o = await org();
    const all = [];
    for (let off = 0; off < 5000; off += 100) {
      const page = await (await call(`/api/organizations/${o}/chat_conversations?limit=100&offset=${off}`)).json();
      all.push(...page);
      if (page.length < 100) break;
    }
    return all;
  }

  // All projects, archived included (their conversations still need a section and a prefix).
  // Only projects with archived == false are valid targets for new conversations.
  async function listProjects() {
    const o = await org();
    const ps = await (await call(`/api/organizations/${o}/projects?limit=200`)).json();
    return ps.map((p) => ({ uuid: p.uuid, name: p.name, description: p.description || '', archived: Boolean(p.archived_at) }));
  }

  // Write a project's description (only with the user's approval of the exact text).
  async function setProjectDescription(projectUuid, description) {
    const o = await org();
    await call(`/api/organizations/${o}/projects/${projectUuid}`, { method: 'PUT', headers: json, body: JSON.stringify({ description }) });
    return 'ok';
  }

  // Sidebar section for a project name: "[Work] - Subproject" -> "Work", "Work - Sub" -> "Work".
  function sectionFor(projectName) {
    const m = projectName.match(/^\s*\[([^\]]+)\]/);
    if (m) return m[1].trim();
    return projectName.split(' - ')[0].trim();
  }

  async function settingsUrl() {
    return `/api/claude_code/organizations/${await org()}/user_settings`;
  }

  async function readStore() {
    const j = await (await call(await settingsUrl())).json();
    const entries = j && j.content && j.content.entries;
    if (!entries || typeof entries[STORE_KEY] !== 'string') throw new Error(`user_settings has no "${STORE_KEY}" entry; the app changed, stop`);
    const store = JSON.parse(entries[STORE_KEY]);
    if (!store || typeof store.state !== 'object') throw new Error('unexpected sidebar store shape; stop');
    const s = store.state;
    for (const [k, v] of [['customGroups', []], ['customGroupAssignments', {}], ['customGroupOrder', {}], ['customGroupFilingStars', []]]) {
      if (s[k] === undefined) s[k] = v;
    }
    if (!Array.isArray(s.customGroups) || typeof s.customGroupAssignments !== 'object') throw new Error('unexpected custom group shape; stop');
    return { entries, store };
  }

  async function writeStore(entries, store) {
    store.updatedAt = Date.now();
    entries[STORE_KEY] = JSON.stringify(store);
    await call(await settingsUrl(), { method: 'PUT', headers: json, body: JSON.stringify({ entries }) });
  }

  // Compact view of every conversation plus the raw sidebar store, for the backup file.
  async function snapshot() {
    const [chats, projects, { entries, store }] = await Promise.all([listChats(), listProjects(), readStore()]);
    const groupName = Object.fromEntries(store.state.customGroups.map((g) => [g.id, g.name]));
    return {
      takenAt: new Date().toISOString(),
      org: await org(),
      projects,
      sections: store.state.customGroups.map((g) => g.name),
      chats: chats.map((c) => {
        const section = groupName[store.state.customGroupAssignments['chat:' + c.uuid]] || null;
        return {
          uuid: c.uuid,
          name: c.name || '',
          project: c.project ? c.project.name : null,
          section,
          pinned: Boolean(c.is_starred) && !section,
          updated_at: c.updated_at,
        };
      }),
      rawSidebarStore: entries[STORE_KEY],
    };
  }

  // What needs work, from a snapshot: no project, wrong/missing section, missing name prefix.
  function pending(snap) {
    const out = { noProject: [], wrongSection: [], noPrefix: [] };
    for (const c of snap.chats) {
      if (!c.project) { out.noProject.push(c); continue; }
      if (!c.pinned && c.section !== sectionFor(c.project)) out.wrongSection.push(c);
      if (!c.name.startsWith(c.project + ' - ')) out.noPrefix.push(c);
    }
    return out;
  }

  // First messages of a conversation, trimmed, to classify and name it cheaply.
  async function readStart(uuid, maxMessages = 3, maxChars = 600) {
    const o = await org();
    const d = await (await call(`/api/organizations/${o}/chat_conversations/${uuid}?tree=True&rendering_mode=messages`)).json();
    return {
      uuid,
      name: d.name || '',
      messages: (d.chat_messages || []).slice(0, maxMessages).map((m) => ({
        sender: m.sender,
        text: (m.content || []).map((b) => b.text || '').join(' ').replace(/\s+/g, ' ').slice(0, maxChars),
      })),
    };
  }

  async function readStarts(uuids, opts = {}) {
    const out = [];
    for (const u of uuids) { out.push(await readStart(u, opts.maxMessages, opts.maxChars)); await sleep(opts.delayMs ?? 500); }
    return out;
  }

  async function patchChat(uuid, body) {
    const o = await org();
    await call(`/api/organizations/${o}/chat_conversations/${uuid}?rendering_mode=raw`, { method: 'PUT', headers: json, body: JSON.stringify(body) });
  }

  // ops: [{uuid, projectUuid?, name?}] -> moves to project and/or renames. Keep batches small
  // (the browser tool times out after ~45 s); returns per-op results.
  async function applyChatOps(ops, delayMs = 700) {
    const results = [];
    for (const op of ops) {
      const body = {};
      if (op.projectUuid) body.project_uuid = op.projectUuid;
      if (op.name) body.name = op.name;
      try { await patchChat(op.uuid, body); results.push({ uuid: op.uuid, ok: true }); }
      catch (e) { results.push({ uuid: op.uuid, ok: false, error: String(e.message || e) }); }
      await sleep(delayMs);
    }
    return results;
  }

  // moves: [{uuid, section}]. Creates missing sections, stars each conversation (required for it
  // to leave "Recents") and assigns it, in a single settings write. Never touches pinned chats:
  // pass only non-pinned conversations.
  async function assignSections(moves, delayMs = 700) {
    const starred = [];
    for (const { uuid } of moves) {
      try { await patchChat(uuid, { is_starred: true }); starred.push(uuid); } catch (e) { /* reported below */ }
      await sleep(delayMs);
    }
    const { entries, store } = await readStore();
    const s = store.state;
    const created = [];
    for (const { uuid, section } of moves) {
      if (!starred.includes(uuid)) continue;
      let g = s.customGroups.find((x) => x.name === section);
      if (!g) { g = { id: 'cg-' + crypto.randomUUID(), name: section, mode: 'cowork' }; s.customGroups.push(g); created.push(section); }
      const key = 'chat:' + uuid;
      const old = s.customGroupAssignments[key];
      if (old && s.customGroupOrder[old]) s.customGroupOrder[old] = s.customGroupOrder[old].filter((k) => k !== key);
      s.customGroupAssignments[key] = g.id;
      s.customGroupOrder[g.id] = (s.customGroupOrder[g.id] || []).filter((k) => k !== key).concat(key);
      if (!s.customGroupFilingStars.includes(key)) s.customGroupFilingStars.push(key);
    }
    await writeStore(entries, store);
    return { assigned: starred.length, failed: moves.filter((m) => !starred.includes(m.uuid)).map((m) => m.uuid), createdSections: created };
  }

  // Undo helpers, fed from a snapshot saved before the run.
  async function restoreSidebarStore(rawSidebarStore) {
    const { entries } = await readStore();
    entries[STORE_KEY] = rawSidebarStore;
    await call(await settingsUrl(), { method: 'PUT', headers: json, body: JSON.stringify({ entries }) });
    return 'sidebar store restored';
  }

  async function restoreChats(snapChats, delayMs = 700) {
    const projects = await listProjects();
    const byName = Object.fromEntries(projects.map((p) => [p.name, p.uuid]));
    return applyChatOps(snapChats.map((c) => ({ uuid: c.uuid, name: c.name || undefined, projectUuid: c.project ? byName[c.project] : undefined })), delayMs);
  }

  window.gapOrg = {
    org, listChats, listProjects, setProjectDescription, sectionFor, snapshot, pending,
    readStart, readStarts, applyChatOps, assignSections,
    restoreSidebarStore, restoreChats,
  };
  return 'gapOrg ready';
})();
