import { useEffect, useMemo, useRef, useState } from "react";
import QRCode from "qrcode";
import { b64decode, b64encode, hexDecode, hexEncode } from "./crypto/bytes";
import { generateIdentity, identityFromPrivate, inboxTokenHex, isInitiator, sharedSecret, type LocalIdentity } from "./crypto/identity";
import { generateMeetCode, meetSlotToken, normalizeMeetCode, openHandshake, sealHandshake, type HandshakeCard } from "./crypto/meet";
import { initializeRatchet, rootKey, type RatchetState } from "./crypto/ratchet";
import { openPacket, sealPayload, type InnerPayload, type PayloadKind } from "./crypto/sealed";
import { convertMsn, decodeFeedVideo, decodeProfile, decodeVideoNote, encodeProfile, encodeVideoNote, maskProfile } from "./crypto/social";
import { relayPost } from "./relay";

type Presence = "online" | "available" | "busy" | "invisible";
type AvatarStyle = "woman" | "man" | "anonim";

interface Profile {
  displayName: string;
  bio: string;
  presence: Presence;
  avatarStyle: AvatarStyle;
  photo?: string;
}

interface Settings {
  shareAvatar: boolean;
  shareAbout: boolean;
  typingIndicator: boolean;
  language: "tr" | "en";
  theme: "obsidian" | "graphite";
}

interface Contact {
  id: string;
  displayName: string;
  alias: string;
  bio: string;
  presence: Presence;
  avatarStyle: string;
  photo?: string;
  avatarHidden: boolean;
  aboutHidden: boolean;
  agreementPub: string;
  signingPub: string;
  inboxToken: string;
  blocked: boolean;
  unread: number;
}

interface Message {
  id: string;
  contactID: string;
  kind: string;
  text: string;
  outgoing: boolean;
  createdAt: number;
  replyTo?: string;
  reaction?: string;
  media?: string;
  viewOnce?: boolean;
  consumed?: boolean;
}

interface Vault {
  onboarded: boolean;
  agreementPrivate: string;
  signingPrivate: string;
  profile: Profile;
  settings: Settings;
  contacts: Contact[];
  messages: Message[];
  sessions: Record<string, SerializedRatchet>;
}

interface SerializedRatchet {
  rootKey: string;
  sendChain: string;
  recvChain: string;
  sendCount: number;
  recvCount: number;
  previousSendCount: number;
}

const PRESENCE: Record<Presence, string> = {
  online: "Çevrimiçi",
  available: "Müsait",
  busy: "Meşgul",
  invisible: "Görünmez",
};

const EMOJI = {
  Yüzler: ["😀", "😂", "😍", "😮", "😢", "🔥", "👍"],
  Kalpler: ["❤️", "🧡", "💛", "💔"],
  Jestler: ["👍", "👎", "👏", "🙏"],
};

function loadVault(): Vault | null {
  const raw = localStorage.getItem("kode.desktop.vault");
  return raw ? (JSON.parse(raw) as Vault) : null;
}

function saveVault(vault: Vault) {
  localStorage.setItem("kode.desktop.vault", JSON.stringify(vault));
}

function playNudge() {
  void (window.kodeDesktop?.nudgeWindow?.() ?? window.kodeDesktop?.shake());
  const audio = new AudioContext();
  const osc = audio.createOscillator();
  osc.frequency.value = 520;
  osc.connect(audio.destination);
  osc.start();
  osc.stop(audio.currentTime + 0.18);
  const root = document.querySelector(".app, .onboard");
  root?.classList.remove("kode-nudge-shake");
  void (root as HTMLElement | null)?.offsetWidth;
  root?.classList.add("kode-nudge-shake");
  window.setTimeout(() => root?.classList.remove("kode-nudge-shake"), 560);
}

function serialize(state: RatchetState): SerializedRatchet {
  return {
    rootKey: b64encode(state.rootKey),
    sendChain: b64encode(state.sendChain),
    recvChain: b64encode(state.recvChain),
    sendCount: state.sendCount,
    recvCount: state.recvCount,
    previousSendCount: state.previousSendCount,
  };
}

function restore(state: SerializedRatchet): RatchetState {
  return {
    rootKey: b64decode(state.rootKey),
    sendChain: b64decode(state.sendChain),
    recvChain: b64decode(state.recvChain),
    sendCount: state.sendCount,
    recvCount: state.recvCount,
    previousSendCount: state.previousSendCount,
  };
}

function Mascot({ style, size, photo }: { style: string; size: number; photo?: string }) {
  const [tick, setTick] = useState(0);
  useEffect(() => {
    const id = window.setInterval(() => setTick((value) => value + 1), 80);
    return () => window.clearInterval(id);
  }, []);
  if (photo) return <img className="mascot" src={photo} width={size} height={size} alt="" />;
  const blink = tick % 38 > 34;
  const glance = tick % 50 < 8 ? -2 : tick % 50 > 40 ? 2 : 0;
  const feminine = style === "woman";
  return (
    <div className="mascot" style={{ width: size, height: size }}>
      <svg width={size} height={size} viewBox="0 0 64 64">
        <circle cx="32" cy="34" r="18" fill={feminine ? "#3a2428" : "#2a2428"} />
        {feminine && <ellipse cx="32" cy="22" rx="16" ry="10" fill="#C81E32" opacity="0.55" />}
        <ellipse cx={24 + glance} cy="32" rx="3" ry={blink ? 0.6 : 3.2} fill="#f4f1ea" />
        <ellipse cx={40 + glance} cy="32" rx="3" ry={blink ? 0.6 : 3.2} fill="#f4f1ea" />
        <path d="M26 42 Q32 46 38 42" stroke="#C81E32" fill="none" strokeWidth="1.6" />
      </svg>
    </div>
  );
}

export function App() {
  const [vault, setVault] = useState<Vault | null>(() => loadVault());
  const [draftName, setDraftName] = useState("");
  const [draftAvatar, setDraftAvatar] = useState<AvatarStyle>("anonim");
  const [activeID, setActiveID] = useState<string | null>(null);
  const [query, setQuery] = useState("");
  const [draft, setDraft] = useState("");
  const [replyTo, setReplyTo] = useState<Message | null>(null);
  const [meetCode, setMeetCode] = useState("");
  const [joinCode, setJoinCode] = useState("");
  const [showMeet, setShowMeet] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  const [showDetail, setShowDetail] = useState(false);
  const [showEmoji, setShowEmoji] = useState(false);
  const [typing, setTyping] = useState("");
  const [presenceMenu, setPresenceMenu] = useState(false);
  const [meetQr, setMeetQr] = useState("");
  const [videoViewOnce, setVideoViewOnce] = useState(false);
  const [showGuide, setShowGuide] = useState(() => localStorage.getItem("kode.desktop.guide") !== "1");
  const [guidePage, setGuidePage] = useState(0);
  const pollRef = useRef(false);
  const identity = useMemo(() => {
    if (!vault) return null;
    return identityFromPrivate(hexDecode(vault.agreementPrivate), hexDecode(vault.signingPrivate));
  }, [vault]);

  function persist(next: Vault) {
    saveVault(next);
    setVault(next);
  }

  function sessionFor(current: Vault, contact: Contact, me: LocalIdentity): RatchetState {
    const existing = current.sessions[contact.id];
    if (existing) return restore(existing);
    const secret = sharedSecret(me.agreementPrivate, hexDecode(contact.agreementPub));
    const initiator = isInitiator(me.kodeID, contact.id);
    const root = rootKey(secret, initiator ? me.kodeID : contact.id, initiator ? contact.id : me.kodeID);
    return initializeRatchet(root, initiator);
  }

  async function transmit(current: Vault, me: LocalIdentity, contact: Contact, kind: PayloadKind, body: Uint8Array, extra?: Partial<InnerPayload>) {
    const state = sessionFor(current, contact, me);
    const packet = sealPayload(
      {
        kind,
        senderKodeID: me.kodeID,
        senderAgreementPub: me.publicIdentity.agreement,
        senderSigningPub: me.publicIdentity.signing,
        body,
        sentAt: Date.now(),
        ...extra,
      },
      state,
      contact.inboxToken,
    );
    current.sessions[contact.id] = serialize(state);
    await relayPost("/v1/send", { mailbox: packet.mailboxHex, id: packet.envelopeID, b: b64encode(packet.blob) });
  }

  function sharedCard(current: Vault, me: LocalIdentity): HandshakeCard {
    const masked = maskProfile({
      displayName: current.profile.displayName,
      bio: current.profile.bio,
      presence: current.profile.presence,
      avatarStyle: current.profile.avatarStyle,
      photoJPEG: current.profile.photo ? b64decode(current.profile.photo.split(",")[1] ?? "") : undefined,
      shareAvatar: current.settings.shareAvatar,
      shareAbout: current.settings.shareAbout,
    });
    return {
      kodeID: me.kodeID,
      displayName: masked.displayName,
      avatarStyle: masked.avatarStyle ?? "anonim",
      agreementPub: me.publicIdentity.agreement,
      signingPub: me.publicIdentity.signing,
      inboxToken: inboxTokenHex(me.publicIdentity.agreement),
      bio: masked.bio,
      presence: masked.presence,
      photoJPEG: masked.photoJPEG,
      avatarHidden: masked.avatarHidden,
      aboutHidden: masked.aboutHidden,
    };
  }

  function applyCard(current: Vault, card: HandshakeCard): Contact {
    const existing = current.contacts.find((item) => item.id === card.kodeID);
    const contact: Contact = {
      id: card.kodeID,
      displayName: card.displayName,
      alias: existing?.alias ?? "",
      bio: card.aboutHidden ? "" : card.bio ?? "",
      presence: (card.presence as Presence) || "available",
      avatarStyle: card.avatarHidden ? "anonim" : card.avatarStyle,
      photo: card.avatarHidden || !card.photoJPEG ? undefined : `data:image/jpeg;base64,${b64encode(card.photoJPEG)}`,
      avatarHidden: card.avatarHidden,
      aboutHidden: card.aboutHidden,
      agreementPub: hexEncode(card.agreementPub),
      signingPub: hexEncode(card.signingPub),
      inboxToken: card.inboxToken,
      blocked: existing?.blocked ?? false,
      unread: existing?.unread ?? 0,
    };
    current.contacts = [...current.contacts.filter((item) => item.id !== contact.id), contact];
    return contact;
  }

  async function broadcastProfile(current: Vault, me: LocalIdentity) {
    const body = encodeProfile(maskProfile({
      displayName: current.profile.displayName,
      bio: current.profile.bio,
      presence: current.profile.presence,
      avatarStyle: current.profile.avatarStyle,
      photoJPEG: current.profile.photo ? b64decode(current.profile.photo.split(",")[1] ?? "") : undefined,
      shareAvatar: current.settings.shareAvatar,
      shareAbout: current.settings.shareAbout,
    }));
    for (const contact of current.contacts.filter((item) => !item.blocked)) {
      await transmit(current, me, contact, "profile", body);
    }
  }

  async function startMeet() {
    if (!vault || !identity) return;
    const code = generateMeetCode();
    setMeetCode(code);
    setMeetQr(await QRCode.toDataURL(`kode://meet/${code}`, { margin: 1, width: 180, color: { dark: "#C81E32", light: "#060608" } }));
    const blob = sealHandshake(sharedCard(vault, identity));
    await relayPost("/v1/handshake/create", { slot: meetSlotToken(code), b: b64encode(blob) });
    const started = Date.now();
    const timer = window.setInterval(async () => {
      if (Date.now() - started > 600_000) {
        window.clearInterval(timer);
        return;
      }
      const polled = await relayPost("/v1/handshake/poll", { slot: meetSlotToken(code) });
      if (polled.json?.b) {
        window.clearInterval(timer);
        const latest = loadVault();
        if (!latest) return;
        const next = structuredClone(latest);
        applyCard(next, openHandshake(b64decode(polled.json.b)));
        persist(next);
        setShowMeet(false);
      }
    }, 1500);
  }

  async function claimMeet() {
    if (!vault || !identity) return;
    const code = normalizeMeetCode(joinCode);
    const blob = sealHandshake(sharedCard(vault, identity));
    const claimed = await relayPost("/v1/handshake/claim", { slot: meetSlotToken(code), b: b64encode(blob) });
    if (!claimed.json?.b) return;
    const next = structuredClone(vault);
    const contact = applyCard(next, openHandshake(b64decode(claimed.json.b)));
    persist(next);
    setActiveID(contact.id);
    setShowMeet(false);
  }

  async function sendText() {
    if (!vault || !identity || !activeID) return;
    const contact = vault.contacts.find((item) => item.id === activeID);
    if (!contact || contact.blocked) return;
    const text = convertMsn(draft.trim());
    if (!text) return;
    const next = structuredClone(vault);
    const id = crypto.randomUUID();
    next.messages.push({
      id,
      contactID: contact.id,
      kind: "text",
      text,
      outgoing: true,
      createdAt: Date.now(),
      replyTo: replyTo?.id,
    });
    persist(next);
    setDraft("");
    setReplyTo(null);
    await transmit(next, identity, contact, "text", new TextEncoder().encode(text), { replyTo: replyTo?.id, messageID: id });
    persist(next);
  }

  async function sendKind(kind: PayloadKind, body: Uint8Array, message: Message) {
    if (!vault || !identity || !activeID) return;
    const contact = vault.contacts.find((item) => item.id === activeID);
    if (!contact) return;
    const next = structuredClone(vault);
    next.messages.push(message);
    persist(next);
    await transmit(next, identity, contact, kind, body, { messageID: message.id, replyTo: message.replyTo });
    persist(next);
  }

  useEffect(() => {
    if (!vault?.onboarded || !identity || pollRef.current) return;
    pollRef.current = true;
    let stopped = false;
    const inbox = inboxTokenHex(identity.publicIdentity.agreement);
    (async () => {
      while (!stopped) {
        const polled = await relayPost("/v1/poll", { mailbox: inbox, waitMs: 5000 });
        const envelopes = polled.json?.envelopes ?? [];
        if (!Array.isArray(envelopes) || envelopes.length === 0) continue;
        const current = loadVault();
        if (!current) continue;
        const me = identityFromPrivate(hexDecode(current.agreementPrivate), hexDecode(current.signingPrivate));
        for (const env of envelopes) {
          const contact = current.contacts.find((item) => item.inboxToken && true);
          // Open against each contact session until one succeeds.
          let opened: InnerPayload | null = null;
          let from: Contact | undefined;
          for (const candidate of current.contacts) {
            try {
              const state = sessionFor(current, candidate, me);
              opened = openPacket(b64decode(env.b), state);
              current.sessions[candidate.id] = serialize(state);
              from = candidate;
              break;
            } catch {
              // try next contact
            }
          }
          await relayPost("/v1/ack", { mailbox: inbox, id: env.id });
          if (!opened || !from) continue;
          if (opened.kind === "typing") {
            setTyping(new TextDecoder().decode(opened.body));
            window.setTimeout(() => setTyping(""), 4000);
            continue;
          }
          if (opened.kind === "profile") {
            const profile = decodeProfile(opened.body);
            from.displayName = profile.displayName || from.displayName;
            from.bio = profile.aboutHidden ? "" : profile.bio ?? "";
            from.presence = (profile.presence as Presence) || from.presence;
            from.avatarHidden = profile.avatarHidden;
            from.aboutHidden = profile.aboutHidden;
            from.avatarStyle = profile.avatarStyle ?? from.avatarStyle;
            continue;
          }
          if (opened.kind === "reaction") {
            const signal = JSON.parse(new TextDecoder().decode(opened.body)) as { messageID: string; emoji: string };
            const target = current.messages.find((item) => item.id === signal.messageID);
            if (target) target.reaction = signal.emoji;
            continue;
          }
          if (opened.kind === "viewOnceOpened") {
            const id = new TextDecoder().decode(opened.body) || opened.messageID || "";
            const target = current.messages.find((item) => item.id === id && item.outgoing);
            if (target) {
              target.consumed = true;
              target.media = undefined;
              target.text = "İzlendi · İmha edildi";
            }
            continue;
          }
          if (opened.kind === "accountDestroyed") {
            current.contacts = current.contacts.filter((item) => item.id !== from?.id);
            current.messages = current.messages.filter((item) => item.contactID !== from?.id);
            if (activeID === from?.id) setActiveID(null);
            continue;
          }
          if (opened.kind === "nudge") {
            playNudge();
          }
          let text = new TextDecoder().decode(opened.body);
          let media: string | undefined;
          let viewOnce = false;
          if (opened.kind === "voice") text = "Sesli not";
          if (opened.kind === "viewOnce") {
            text = "Tek kullanımlık fotoğraf";
            media = `data:image/jpeg;base64,${b64encode(opened.body)}`;
            viewOnce = true;
          }
          if (opened.kind === "videoNote") {
            const video = decodeVideoNote(opened.body);
            text = video?.viewOnce ? "Tek izlenmelik video" : "Video not";
            viewOnce = Boolean(video?.viewOnce);
            if (video) media = `data:video/mp4;base64,${b64encode(video.mp4)}`;
          }
          if (opened.kind === "feedVideo") {
            const card = decodeFeedVideo(opened.body);
            text = card ? `🎬 ${card.title}` : "KODE video";
          }
          if (opened.kind === "screenshotAlert") text = "Ekran görüntüsü alındı";
          if (opened.kind === "nudge") text = "Titreşim";
          current.messages.push({
            id: opened.messageID ?? crypto.randomUUID(),
            contactID: from.id,
            kind: opened.kind,
            text,
            outgoing: false,
            createdAt: Date.now(),
            replyTo: opened.replyTo,
            media,
            viewOnce,
          });
          from.unread += 1;
          void contact;
        }
        persist(current);
      }
    })();
    return () => {
      stopped = true;
      pollRef.current = false;
    };
  }, [vault?.onboarded, identity]);

  const guideEnglish = vault?.settings.language === "en";
  const guideCards = guideEnglish
    ? [
        ["Zero signup, full privacy", "No phone number or email. Your keys stay only on this device. Every message expires within 24 hours and chats clear automatically — your contacts list stays intact."],
        ["Meet password & QR", "Open a direct encrypted line with a single-use 10-minute password or QR code."],
        ["Radio, view-once & destroy", "Push-to-talk radio, photos and videos that vanish after opening, screenshot alerts, and one-tap Destroy Account."],
      ]
    : [
        ["Sıfır Kayıt, Tam Gizlilik", "Telefon numarası veya e-posta yok; anahtarların sadece cihazında durur. Her mesaj en fazla 24 saat saklanır ve sohbet otomatik temizlenir; kişi listen silinmez."],
        ["Buluşma Parolası & QR", "Karşı tarafla 10 dakikalık tek kullanımlık parola veya QR kodla doğrudan şifreli hat kur."],
        ["Telsiz, Tek Kullanımlık & İmha", "Bas-konuş telsiz, açılınca imha olan fotoğraf/video, ekran görüntüsü uyarısı ve tek tuşla Hesabı İmha Et."],
      ];

  if (showGuide) {
    const last = guidePage === guideCards.length - 1;
    return (
      <div className="onboard">
        <div className="card">
          <button className="iconbtn" onClick={() => { localStorage.setItem("kode.desktop.guide", "1"); setShowGuide(false); }}>{guideEnglish ? "Skip" : "Atla"}</button>
          <h1>{guideCards[guidePage][0]}</h1>
          <p>{guideCards[guidePage][1]}</p>
          <button className="meet" onClick={() => {
            if (last) {
              localStorage.setItem("kode.desktop.guide", "1");
              setShowGuide(false);
            } else {
              setGuidePage((page) => page + 1);
            }
          }}>{last ? (guideEnglish ? "Get Started" : "Başla") : (guideEnglish ? "Next" : "İleri")}</button>
        </div>
      </div>
    );
  }

  if (!vault?.onboarded) {
    return (
      <div className="onboard">
        <div className="card">
          <h1>KODE</h1>
          <p>Kayıt yok. Numara yok. İz yok.</p>
          <input className="search" style={{ width: "100%", margin: "8px 0" }} placeholder="Görünen Ad" value={draftName} onChange={(e) => setDraftName(e.target.value)} />
          <div className="row">
            {(["woman", "man", "anonim"] as AvatarStyle[]).map((style) => (
              <button key={style} className="iconbtn" onClick={() => setDraftAvatar(style)}>
                <Mascot style={style} size={54} />
              </button>
            ))}
          </div>
          <button
            className="meet"
            style={{ width: "100%" }}
            onClick={() => {
              const name = draftName.trim();
              if (!name) return;
              const id = generateIdentity();
              persist({
                onboarded: true,
                agreementPrivate: hexEncode(id.agreementPrivate),
                signingPrivate: hexEncode(id.signingPrivate),
                profile: { displayName: name, bio: "Güvenlik için KODE", presence: "available", avatarStyle: draftAvatar },
                settings: { shareAvatar: true, shareAbout: true, typingIndicator: true, language: "tr", theme: "obsidian" },
                contacts: [],
                messages: [],
                sessions: {},
              });
            }}
          >
            Başla
          </button>
        </div>
      </div>
    );
  }

  const active = vault.contacts.find((item) => item.id === activeID) ?? null;
  const visible = vault.contacts.filter((item) => `${item.alias} ${item.displayName}`.toLowerCase().includes(query.toLowerCase()));
  const thread = vault.messages.filter((item) => item.contactID === activeID);

  return (
    <div className={`app ${vault.settings.theme}`} onDragOver={(e) => e.preventDefault()} onDrop={(e) => {
      e.preventDefault();
      const file = e.dataTransfer.files[0];
      if (!file || !active) return;
      const reader = new FileReader();
      reader.onload = () => {
        const dataUrl = String(reader.result);
        const bytes = b64decode(dataUrl.split(",")[1] ?? "");
        const id = crypto.randomUUID();
        void sendKind("viewOnce", bytes, { id, contactID: active.id, kind: "viewOnce", text: "Tek kullanımlık fotoğraf", outgoing: true, createdAt: Date.now(), media: dataUrl, viewOnce: true });
      };
      reader.readAsDataURL(file);
    }}>
      <aside className="sidebar">
        <div className="profile">
          <Mascot style={vault.profile.avatarStyle} size={56} photo={vault.profile.photo} />
          <div>
            <h1>{vault.profile.displayName}</h1>
            <button className="pill" onClick={() => setPresenceMenu((value) => !value)}>{PRESENCE[vault.profile.presence]}</button>
            {presenceMenu && (
              <div>
                {(Object.keys(PRESENCE) as Presence[]).map((presence) => (
                  <button key={presence} className="iconbtn" onClick={() => {
                    const next = structuredClone(vault);
                    next.profile.presence = presence;
                    persist(next);
                    setPresenceMenu(false);
                    if (identity) void broadcastProfile(next, identity);
                  }}>{PRESENCE[presence]}</button>
                ))}
              </div>
            )}
          </div>
        </div>
        <button className="meet" onClick={() => { setShowMeet(true); void startMeet(); }}>Buluşma Kodu / QR</button>
        <input className="search" placeholder="Kişi ara" value={query} onChange={(e) => setQuery(e.target.value)} />
        <div className="chat-list">
          {visible.map((contact) => (
            <button key={contact.id} className={`chat-row ${contact.id === activeID ? "active" : ""}`} onClick={() => {
              setActiveID(contact.id);
              const next = structuredClone(vault);
              const found = next.contacts.find((item) => item.id === contact.id);
              if (found) found.unread = 0;
              persist(next);
            }}>
              <Mascot style={contact.avatarHidden ? "anonim" : contact.avatarStyle} size={44} photo={contact.avatarHidden ? undefined : contact.photo} />
              <span>
                <strong>{contact.alias || contact.displayName}</strong>
                <div style={{ color: "#a39b90", fontSize: 12 }}>{contact.aboutHidden ? "" : `${PRESENCE[contact.presence] ?? ""} ${contact.bio}`}</div>
              </span>
              {contact.unread > 0 && <span className="badge">{contact.unread}</span>}
            </button>
          ))}
        </div>
        <button className="iconbtn" style={{ margin: 12 }} onClick={() => setShowSettings(true)}>Ayarlar</button>
      </aside>
      <main className="main" style={{ position: "relative" }}>
        {active ? (
          <>
            <div className="header">
              <button className="iconbtn" onClick={() => setShowDetail(true)}>
                <strong>{active.alias || active.displayName}</strong>
                <div style={{ color: "#a39b90", fontSize: 12 }}>{typing && vault.settings.typingIndicator ? typingLabel(typing) : active.aboutHidden ? "" : PRESENCE[active.presence]}</div>
              </button>
              <button className="iconbtn" onClick={() => {
                const id = crypto.randomUUID();
                void sendKind("nudge", new TextEncoder().encode("nudge"), { id, contactID: active.id, kind: "nudge", text: "Titreşim", outgoing: true, createdAt: Date.now() });
                playNudge();
              }}>Titreşim</button>
            </div>
            <div className="messages">
              {thread.map((message) => (
                <div key={message.id} className={`bubble ${message.outgoing ? "mine" : "theirs"}`} onContextMenu={(e) => {
                  e.preventDefault();
                  setReplyTo(message);
                }}>
                  {message.replyTo && <div className="quote">{vault.messages.find((item) => item.id === message.replyTo)?.text ?? "Yanıt"}</div>}
                  {message.kind === "voice" && message.media ? <VoicePlayer src={message.media} /> : null}
                  {message.kind === "videoNote" && message.media && !message.viewOnce ? <video className="video" src={message.media} controls /> : null}
                  {message.kind === "screenshotAlert" ? (
                    <div style={{ textAlign: "center", opacity: 0.75 }}>{message.text}</div>
                  ) : (message.viewOnce || message.kind === "viewOnce") && !message.consumed && message.outgoing ? (
                    <div>Gönderildi · Açılması bekleniyor</div>
                  ) : (message.viewOnce || message.kind === "viewOnce") && !message.consumed ? (
                    <ViewOnce media={message.media} onDone={() => {
                      const next = structuredClone(vault);
                      const found = next.messages.find((item) => item.id === message.id);
                      if (found) { found.consumed = true; found.media = undefined; found.text = "İzlendi · İmha edildi"; }
                      persist(next);
                      if (identity && active) {
                        void transmit(next, identity, active, "viewOnceOpened", new TextEncoder().encode(message.id), { messageID: message.id });
                      }
                    }} />
                  ) : (
                    !(message.kind === "voice" || (message.kind === "videoNote" && !message.viewOnce)) && <div>{message.text}</div>
                  )}
                  <div className="reactions">
                    {["❤️", "😂", "👍", "🔥"].map((emoji) => (
                      <button key={emoji} className="iconbtn" onClick={() => {
                        const next = structuredClone(vault);
                        const found = next.messages.find((item) => item.id === message.id);
                        if (found) found.reaction = emoji;
                        persist(next);
                        if (identity) void transmit(next, identity, active, "reaction", new TextEncoder().encode(JSON.stringify({ messageID: message.id, emoji })));
                      }}>{emoji}</button>
                    ))}
                    <button className="iconbtn" onClick={() => setReplyTo(message)}>Yanıtla</button>
                  </div>
                  {message.reaction && <div>{message.reaction}</div>}
                  <div style={{ fontSize: 11, opacity: 0.7 }}>{new Date(message.createdAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", hour12: false })}</div>
                </div>
              ))}
            </div>
            {replyTo && <div style={{ padding: "0 12px" }}>Yanıt: {replyTo.text} <button onClick={() => setReplyTo(null)}>Kapat</button></div>}
            {showEmoji && (
              <div style={{ padding: 12 }}>
                {Object.entries(EMOJI).map(([name, items]) => (
                  <div key={name}>
                    <strong>{name}</strong>
                    <div>{items.map((emoji) => <button key={emoji} className="iconbtn" onClick={() => setDraft((value) => value + emoji)}>{emoji}</button>)}</div>
                  </div>
                ))}
              </div>
            )}
            <div className="composer">
              <button className="iconbtn" onClick={() => setShowEmoji((value) => !value)}>☺</button>
              <HoldTalk onAudio={(bytes, url) => {
                const id = crypto.randomUUID();
                void sendKind("voice", bytes, { id, contactID: active.id, kind: "voice", text: "Sesli not", outgoing: true, createdAt: Date.now(), media: url, replyTo: replyTo?.id });
              }} />
              <label className="row"><input type="checkbox" checked={videoViewOnce} onChange={(e) => setVideoViewOnce(e.target.checked)} />1</label>
              <VideoNoteButton viewOnce={videoViewOnce} onVideo={(bytes, url, viewOnce) => {
                const id = crypto.randomUUID();
                void sendKind("videoNote", encodeVideoNote(viewOnce, 4, bytes), { id, contactID: active.id, kind: "videoNote", text: viewOnce ? "Tek izlenmelik video" : "Video not", outgoing: true, createdAt: Date.now(), media: url, viewOnce, replyTo: replyTo?.id });
              }} />
              <textarea
                value={draft}
                placeholder="Mesaj"
                onChange={(e) => {
                  setDraft(e.target.value);
                  if (vault.settings.typingIndicator && identity) {
                    void transmit(structuredClone(vault), identity, active, "typing", new TextEncoder().encode(e.target.value ? "typing" : "idle"));
                  }
                }}
                onKeyDown={(e) => {
                  if (e.key === "Enter" && !e.shiftKey) {
                    e.preventDefault();
                    void sendText();
                  }
                }}
              />
              <button className="send" onClick={() => void sendText()}>Gönder</button>
            </div>
          </>
        ) : (
          <div className="onboard"><p>Bir sohbet seçin veya buluşma kodu paylaşın.</p></div>
        )}
        {showDetail && active && (
          <div className="drawer">
            <h2>{active.alias || active.displayName}</h2>
            <p>{active.aboutHidden ? "" : active.bio}</p>
            <p>{active.aboutHidden ? "" : PRESENCE[active.presence]}</p>
            <input className="search" placeholder="Takma ad" defaultValue={active.alias} onBlur={(e) => {
              const next = structuredClone(vault);
              const found = next.contacts.find((item) => item.id === active.id);
              if (found) found.alias = e.target.value;
              persist(next);
            }} />
            <button className="iconbtn" onClick={() => {
              const next = structuredClone(vault);
              next.messages = next.messages.filter((item) => item.contactID !== active.id);
              persist(next);
            }}>Sohbeti temizle</button>
            <button className="iconbtn" onClick={() => {
              const next = structuredClone(vault);
              next.contacts = next.contacts.filter((item) => item.id !== active.id);
              next.messages = next.messages.filter((item) => item.contactID !== active.id);
              persist(next);
              setActiveID(null);
              setShowDetail(false);
            }}>Sohbeti sil</button>
            <button className="iconbtn" onClick={() => {
              const next = structuredClone(vault);
              const found = next.contacts.find((item) => item.id === active.id);
              if (found) found.blocked = !found.blocked;
              persist(next);
            }}>{active.blocked ? "Engeli kaldır" : "Engelle"}</button>
            <button className="iconbtn" onClick={() => setShowDetail(false)}>Kapat</button>
          </div>
        )}
      </main>
      {showMeet && (
        <div className="modal">
          <div className="card">
            <h2>Buluşma Kodu</h2>
            <p style={{ fontSize: 28, letterSpacing: 1 }}>{meetCode}</p>
            {meetQr && <img src={meetQr} alt="QR" width={180} height={180} />}
            <p>kode://meet/{meetCode}</p>
            <input className="search" style={{ width: "100%" }} placeholder="Karşı kod" value={joinCode} onChange={(e) => setJoinCode(e.target.value)} />
            <button className="meet" onClick={() => void claimMeet()}>Kodu kullan</button>
            <button className="iconbtn" onClick={() => setShowMeet(false)}>Kapat</button>
          </div>
        </div>
      )}
      {showSettings && (
        <div className="modal">
          <div className="card">
            <h2>Ayarlar</h2>
            <label className="row">Görünen Ad<input value={vault.profile.displayName} onChange={(e) => {
              const next = structuredClone(vault);
              next.profile.displayName = e.target.value;
              persist(next);
              if (identity) void broadcastProfile(next, identity);
            }} /></label>
            <label className="row">Hakkında<input value={vault.profile.bio} onChange={(e) => {
              const next = structuredClone(vault);
              next.profile.bio = e.target.value;
              persist(next);
              if (identity) void broadcastProfile(next, identity);
            }} /></label>
            <label className="row">Profil fotoğrafı<input type="file" accept="image/*" onChange={(e) => {
              const file = e.target.files?.[0];
              if (!file) return;
              const reader = new FileReader();
              reader.onload = () => {
                const next = structuredClone(vault);
                next.profile.photo = String(reader.result);
                persist(next);
                if (identity) void broadcastProfile(next, identity);
              };
              reader.readAsDataURL(file);
            }} /></label>
            <div className="row">
              {(["woman", "man", "anonim"] as AvatarStyle[]).map((style) => (
                <button key={style} className="iconbtn" onClick={() => {
                  const next = structuredClone(vault);
                  next.profile.avatarStyle = style;
                  persist(next);
                  if (identity) void broadcastProfile(next, identity);
                }}>
                  <Mascot style={style} size={40} />
                </button>
              ))}
            </div>
            <label className="row">Profil Fotoğrafı / Avatarı Göster<input type="checkbox" checked={vault.settings.shareAvatar} onChange={(e) => {
              const next = structuredClone(vault);
              next.settings.shareAvatar = e.target.checked;
              persist(next);
              if (identity) void broadcastProfile(next, identity);
            }} /></label>
            <label className="row">Hakkında ve Durumu Göster<input type="checkbox" checked={vault.settings.shareAbout} onChange={(e) => {
              const next = structuredClone(vault);
              next.settings.shareAbout = e.target.checked;
              persist(next);
              if (identity) void broadcastProfile(next, identity);
            }} /></label>
            <label className="row">Yazıyor / Kaydediyor Göstergesi<input type="checkbox" checked={vault.settings.typingIndicator} onChange={(e) => {
              const next = structuredClone(vault);
              next.settings.typingIndicator = e.target.checked;
              persist(next);
            }} /></label>
            <label className="row">Tema
              <select value={vault.settings.theme} onChange={(e) => {
                const next = structuredClone(vault);
                next.settings.theme = e.target.value as "obsidian" | "graphite";
                persist(next);
              }}>
                <option value="obsidian">Obsidyen</option>
                <option value="graphite">Grafit</option>
              </select>
            </label>
            <label className="row">Dil
              <select value={vault.settings.language} onChange={(e) => {
                const next = structuredClone(vault);
                next.settings.language = e.target.value as "tr" | "en";
                persist(next);
              }}>
                <option value="tr">Türkçe</option>
                <option value="en">English</option>
              </select>
            </label>
            <button className="danger" onClick={() => {
              if (!identity) return;
              const current = structuredClone(vault);
              void (async () => {
                for (const contact of current.contacts.filter((item) => !item.blocked)) {
                  await transmit(current, identity, contact, "accountDestroyed", new TextEncoder().encode("destroyed"));
                }
                await relayPost("/v1/inbox/purge", { mailbox: inboxTokenHex(identity.publicIdentity.agreement) });
                localStorage.removeItem("kode.desktop.vault");
                setVault(null);
                setShowSettings(false);
              })();
            }}>Hesabı İmha Et</button>
            <button className="iconbtn" onClick={() => { setGuidePage(0); setShowGuide(true); }}>{vault.settings.language === "en" ? "How KODE Works" : "KODE Nasıl Çalışır?"}</button>
            <button className="iconbtn" onClick={() => setShowSettings(false)}>Kapat</button>
          </div>
        </div>
      )}
    </div>
  );
}

function typingLabel(state: string) {
  if (state === "recordingAudio") return "ses kaydediyor…";
  if (state === "recordingVideo") return "video kaydediyor…";
  if (state === "typing") return "yazıyor…";
  return "";
}

function VoicePlayer({ src }: { src: string }) {
  const ref = useRef<HTMLAudioElement>(null);
  const [rate, setRate] = useState(1);
  return (
    <div className="voice">
      <audio ref={ref} src={src} controls onClick={(e) => {
        const audio = e.currentTarget;
        if (audio.duration) audio.currentTime = (e.nativeEvent.offsetX / audio.clientWidth) * audio.duration;
      }} />
      <button className="iconbtn" onClick={() => {
        const next = rate === 1 ? 1.5 : rate === 1.5 ? 2 : 1;
        setRate(next);
        if (ref.current) ref.current.playbackRate = next;
      }}>{rate}×</button>
    </div>
  );
}

function ViewOnce({ media, onDone }: { media?: string; onDone: () => void }) {
  const [open, setOpen] = useState(false);
  const [left, setLeft] = useState(10);
  useEffect(() => {
    if (!open) return;
    const started = Date.now();
    const id = window.setInterval(() => {
      const remain = Math.max(0, 10 - (Date.now() - started) / 1000);
      setLeft(remain);
      if (remain <= 0) {
        window.clearInterval(id);
        onDone();
      }
    }, 100);
    return () => window.clearInterval(id);
  }, [open, onDone]);
  if (!open) return <button className="once" onClick={() => setOpen(true)}>1 · Açmak için dokun</button>;
  return (
    <div className="once" onClick={onDone}>
      {media?.startsWith("data:video") ? <video className="video" src={media} autoPlay /> : media ? <img src={media} alt="" style={{ maxWidth: 220, borderRadius: 12 }} /> : null}
      <div>{Math.ceil(left)}</div>
    </div>
  );
}

function HoldTalk({ onAudio }: { onAudio: (bytes: Uint8Array, url: string) => void }) {
  const recorder = useRef<MediaRecorder | null>(null);
  async function start() {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
    const mime = MediaRecorder.isTypeSupported("audio/mp4") ? "audio/mp4" : "audio/webm";
    const media = new MediaRecorder(stream, { mimeType: mime });
    const chunks: BlobPart[] = [];
    media.ondataavailable = (event) => chunks.push(event.data);
    media.onstop = async () => {
      const blob = new Blob(chunks, { type: mime });
      const bytes = new Uint8Array(await blob.arrayBuffer());
      onAudio(bytes, URL.createObjectURL(blob));
      stream.getTracks().forEach((track) => track.stop());
    };
    recorder.current = media;
    media.start();
  }
  return <button className="iconbtn" onMouseDown={() => void start()} onMouseUp={() => recorder.current?.stop()} onKeyDown={(e) => { if (e.key === " ") void start(); }} onKeyUp={(e) => { if (e.key === " ") recorder.current?.stop(); }}>Telsiz</button>;
}

function VideoNoteButton({ viewOnce, onVideo }: { viewOnce: boolean; onVideo: (bytes: Uint8Array, url: string, viewOnce: boolean) => void }) {
  return <button className="iconbtn" onClick={async () => {
    const stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: true });
    const mime = MediaRecorder.isTypeSupported("video/mp4") ? "video/mp4" : "video/webm";
    const media = new MediaRecorder(stream, { mimeType: mime });
    const chunks: BlobPart[] = [];
    media.ondataavailable = (event) => chunks.push(event.data);
    media.onstop = async () => {
      const blob = new Blob(chunks, { type: mime });
      onVideo(new Uint8Array(await blob.arrayBuffer()), URL.createObjectURL(blob), viewOnce);
      stream.getTracks().forEach((track) => track.stop());
    };
    media.start();
    window.setTimeout(() => media.state === "recording" && media.stop(), 10000);
  }}>Video</button>;
}
