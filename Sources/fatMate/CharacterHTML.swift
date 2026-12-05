import Foundation

enum CharacterHTML {
    static let html: String = #"""
<!doctype html>
<html lang="ja" data-accent="koke">
<head>
<meta charset="utf-8">
<style>
:root {
  --n-h: 98;
  --bg-surface:     oklch(0.995 0.002 var(--n-h));
  --bg-subtle:      oklch(0.950 0.007 var(--n-h));
  --bg-elevated:    oklch(1 0 0);
  --border-subtle:  oklch(0.895 0.008 var(--n-h));
  --border-control: oklch(0.620 0.012 var(--n-h));
  --text-primary:   oklch(0.250 0.010 var(--n-h));
  --text-secondary: oklch(0.480 0.012 var(--n-h));

  --accent-solid:   oklch(0.490 0.082 133);
  --accent-text:    oklch(0.470 0.085 133);
  --accent-tint:    oklch(0.935 0.030 133);

  --success-text:   oklch(0.480 0.095 168);
  --warning-text:   oklch(0.500 0.098 70);
  --warning-tint:   oklch(0.955 0.035 85);
  --error-text:     oklch(0.500 0.150 27);
  --error-tint:     oklch(0.950 0.025 27);

  --ease-standard:  cubic-bezier(0.2, 0, 0, 1);
  --ease-out:       cubic-bezier(0, 0, 0.2, 1);
  --ease-in:        cubic-bezier(0.4, 0, 1, 1);
  --ease-spring:    cubic-bezier(0.22, 1.25, 0.36, 1);

  --eye-x: 0px;
  --eye-y: 0px;
  --kun-size: 96px;
}

:root[data-accent="kohaku"] {
  --n-h: 72;
  --accent-solid:   oklch(0.540 0.115 62);
  --accent-text:    oklch(0.490 0.115 58);
  --accent-tint:    oklch(0.940 0.036 72);
}

* { box-sizing: border-box; user-select: none; -webkit-user-select: none; }

html, body {
  margin: 0;
  padding: 0;
  width: 100%;
  height: 100%;
  overflow: hidden;
  background: transparent;
  font-family: -apple-system, BlinkMacSystemFont, "Hiragino Sans", sans-serif;
}

.stage {
  position: relative;
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: flex-end;
  padding-bottom: 6px;
}

/* ミニ吹き出し */
.bubble {
  position: absolute;
  top: 4px;
  left: 50%;
  transform: translateX(-50%) translateY(6px) scale(0.92);
  max-width: calc(100% - 12px);
  padding: 4px 9px;
  border-radius: 10px 3px;
  background: var(--bg-elevated);
  border: 1.5px solid var(--accent-text);
  color: var(--text-primary);
  font-size: 11px;
  font-weight: 500;
  line-height: 1.25;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  box-shadow: 0 3px 10px rgba(0, 0, 0, 0.14);
  opacity: 0;
  pointer-events: none;
  transition: opacity 180ms var(--ease-out), transform 220ms var(--ease-spring);
  z-index: 10;
}
.bubble.show {
  opacity: 1;
  transform: translateX(-50%) translateY(0) scale(1);
}
.bubble[data-tone="warning"] {
  background: var(--warning-tint);
  border-color: var(--warning-text);
  color: var(--warning-text);
}
.bubble[data-tone="error"] {
  background: var(--error-tint);
  border-color: var(--error-text);
  color: var(--error-text);
}

/* キャラ本体ラッパ */
.kun-wrap {
  position: relative;
  width: var(--kun-size);
  height: var(--kun-size);
  display: flex;
  align-items: center;
  justify-content: center;
  transform-origin: center bottom;
  filter: drop-shadow(0 3px 6px rgba(0, 0, 0, 0.18));
}

.kun-flip {
  width: 100%;
  height: 100%;
  transform-origin: center center;
  transition: transform 140ms var(--ease-out);
}
[data-facing="left"] .kun-flip {
  transform: scaleX(-1);
}

/* ---- Claude くん (claude-room 完全移植 + デスクトップ拡張) ---- */
.kun { display: block; width: 100%; height: 100%; overflow: visible; }
.kun * { stroke-linecap: round; stroke-linejoin: round; }
.kun-body { fill: var(--accent-tint); stroke: var(--accent-text); stroke-width: 2; transition: fill 200ms ease, stroke 200ms ease; }
.kun-sprout { fill: var(--accent-solid); transition: fill 200ms ease; }
.kun-stem { stroke: var(--accent-text); stroke-width: 2; fill: none; }
.kun-face circle:not(.kun-cheek) { fill: var(--text-primary); }
.kun-face path { stroke: var(--text-primary); stroke-width: 2; fill: none; }
.kun-face .mouth-o { fill: var(--text-primary); stroke: none; }
.kun-cheek { fill: var(--warning-tint); stroke: var(--warning-text); stroke-width: 0.6; opacity: 0.85; transition: opacity 200ms ease; }
.kun-hand-l, .kun-hand-r, .kun-hand-raise { stroke: var(--accent-text); stroke-width: 2.5; fill: none; }
.kun-sweat { fill: var(--bg-surface); stroke: var(--accent-text); stroke-width: 1.2; }
.kun-prop-type rect { fill: var(--bg-subtle); stroke: var(--border-control); stroke-width: 1.2; }
.kun-prop-type path { stroke: var(--text-secondary); stroke-width: 1.2; }
.kun-prop-ask circle { fill: var(--warning-tint); stroke: var(--warning-text); stroke-width: 1.5; }
.kun-prop-ask path { stroke: var(--warning-text); stroke-width: 1.6; fill: none; }
.kun-prop-zz path { stroke: var(--text-secondary); stroke-width: 1.4; fill: none; }
.kun-prop-err path { stroke: var(--error-text); stroke-width: 3; fill: none; }

/* 既定ではすべて隠し、状態ごとに出す */
.kun [class^="eyes-"], .kun [class^="mouth-"], .kun [class^="kun-prop-"],
.kun .kun-hand-raise, .kun .kun-sweat { display: none; }

.kun g, .kun path, .kun ellipse, .kun circle { transform-box: fill-box; transform-origin: center; }
.kun .kun-bob, .kun .kun-body { transform-origin: center bottom; }
.kun .kun-sproutg { transform-origin: center bottom; }

/* 視線追従レイヤー */
.kun-eyes-track {
  transform: translate(var(--eye-x), var(--eye-y));
  transition: transform 60ms linear;
}

/* 状態別の顔・小物 */
[data-state="working"] .eyes-open, [data-state="working"] .mouth-smile,
[data-state="working"] .kun-prop-type { display: inline; }

[data-state="relax"] .eyes-open, [data-state="relax"] .mouth-smile { display: inline; }

[data-state="idle"] .eyes-closed, [data-state="idle"] .mouth-flat,
[data-state="idle"] .kun-prop-zz { display: inline; }
[data-state="idle"] .kun-body { fill: var(--bg-subtle); }

[data-state="done"] .eyes-happy, [data-state="done"] .mouth-smile,
[data-state="done"] .kun-prop-done { display: inline; }
.kun-prop-done path { stroke: var(--accent-text); stroke-width: 1.5; fill: none; }

[data-state="waiting"] .eyes-up, [data-state="waiting"] .mouth-o,
[data-state="waiting"] .kun-hand-raise, [data-state="waiting"] .kun-prop-ask,
[data-state="question"] .eyes-up, [data-state="question"] .mouth-o,
[data-state="question"] .kun-hand-raise, [data-state="question"] .kun-prop-ask { display: inline; }
[data-state="waiting"] .kun-hand-r, [data-state="question"] .kun-hand-r { display: none; }

[data-state="error"] .eyes-x, [data-state="error"] .mouth-wave,
[data-state="error"] .kun-sweat, [data-state="error"] .kun-prop-err,
[data-state="error"] .kun-prop-smoke { display: inline; }
[data-state="error"] .kun-body { fill: var(--error-tint); stroke: var(--error-text); }

[data-state="stale"] .eyes-flat, [data-state="stale"] .mouth-flat,
[data-state="stale"] .kun-sweat, [data-state="stale"] .kun-prop-stale { display: inline; }
[data-state="stale"] .kun-body { fill: var(--bg-subtle); stroke: var(--text-secondary); }
[data-state="stale"] .kun-sprout { fill: var(--text-secondary); }
.kun-prop-stale path { stroke: var(--text-secondary); stroke-width: 2.4; fill: none; }

/* 作業の種類ごとの小物 */
.kun-prop-laptop .lt-screen { fill: var(--bg-surface); stroke: var(--accent-text); stroke-width: 1.5; }
.kun-prop-laptop .lt-base { fill: var(--bg-subtle); stroke: var(--accent-text); stroke-width: 1.5; stroke-linejoin: round; }
.kun-prop-laptop path:not(.lt-base) { stroke: var(--accent-text); stroke-width: 1.6; fill: none; }
.kun-prop-book .bk-cover { fill: var(--bg-surface); stroke: var(--accent-text); stroke-width: 1.5; stroke-linejoin: round; }
.kun-prop-book .bk-spine { stroke: var(--accent-text); stroke-width: 1.2; fill: none; }
.kun-prop-book .bk-page { fill: var(--bg-elevated); stroke: var(--border-control); stroke-width: 1; }
.kun-prop-term .tm-screen { fill: var(--text-primary); stroke: var(--text-primary); stroke-width: 1.5; }
.kun-prop-term path:not(.tm-stand) { stroke: var(--bg-surface); stroke-width: 1.6; fill: none; }
.kun-prop-term .tm-stand { stroke: var(--text-secondary); stroke-width: 1.6; fill: none; }
.kun-prop-web .wb-lens { fill: var(--accent-tint); stroke: var(--accent-text); stroke-width: 2; }
.kun-prop-web .wb-handle { stroke: var(--accent-text); stroke-width: 2.6; fill: none; }
.kun-prop-think .th-bubble { fill: var(--bg-surface); stroke: var(--border-control); stroke-width: 1.4; }
.kun-prop-think path:not(.th-bubble) { stroke: var(--text-secondary); stroke-width: 2.6; fill: none; }
.kun-prop-clip rect { fill: var(--bg-surface); stroke: var(--accent-text); stroke-width: 1.4; }
.kun-prop-clip path { stroke: var(--accent-text); stroke-width: 1.4; fill: none; }
.kun-prop-idea .id-bulb { fill: var(--warning-tint); stroke: var(--warning-text); stroke-width: 1.4; }
.kun-prop-idea path:not(.id-bulb) { stroke: var(--warning-text); stroke-width: 1.4; fill: none; }
.kun-prop-smoke circle { fill: var(--bg-surface); stroke: var(--text-secondary); stroke-width: 1; }
.kun-prop-music path, .kun-prop-music circle { stroke: var(--accent-text); stroke-width: 1.5; fill: none; }
.kun-prop-music circle { fill: var(--accent-solid); }

.kun-glasses { display: none; fill: none; stroke: var(--text-primary); stroke-width: 1.4; stroke-linecap: round; }
.kun-face .kun-glasses circle { fill: none; }
.kun-glasses .gl-glint { stroke: var(--bg-surface); stroke-width: 1.2; opacity: 0; }

/* 歩行中・ドラッグ中・落下中は小物を一時的に隠す */
[data-motion="stand"][data-state="working"]:is([data-activity="code"], [data-activity="read"]) .kun-glasses,
[data-motion="sit"][data-state="working"]:is([data-activity="code"], [data-activity="read"]) .kun-glasses { display: inline; }

:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="code"] .kun-prop-laptop,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="read"] .kun-prop-book,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="terminal"] .kun-prop-term,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="web"] .kun-prop-web,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="think"] .kun-prop-think,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="delegate"] .kun-prop-clip,
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"][data-activity="music"] .kun-prop-music { display: inline; }

:is([data-motion="stand"], [data-motion="sit"])[data-state="working"]:is([data-activity="code"], [data-activity="read"], [data-activity="terminal"], [data-activity="web"], [data-activity="delegate"], [data-activity="music"]) .kun-prop-type { display: none; }
:is([data-motion="stand"], [data-motion="sit"])[data-state="working"]:is([data-activity="terminal"], [data-activity="web"], [data-activity="delegate"]) .kun-hand-r { display: none; }

/* 歩いているとき・ドラッグ中・落下中は小物を隠してすっきり見せる */
:is([data-motion="walk"], [data-motion="drag"], [data-motion="fall"]) [class^="kun-prop-"] { display: none !important; }
:is([data-motion="walk"], [data-motion="drag"], [data-motion="fall"]) .kun-glasses { display: none !important; }

/* ドラッグ中・落下中の表情オーバーライド */
:is([data-motion="drag"], [data-motion="fall"]) [class^="eyes-"],
:is([data-motion="drag"], [data-motion="fall"]) [class^="mouth-"] { display: none !important; }
:is([data-motion="drag"], [data-motion="fall"]) .eyes-up { display: inline !important; }
:is([data-motion="drag"], [data-motion="fall"]) .mouth-o { display: inline !important; }
[data-motion="drag"] .kun-hand-raise { display: inline !important; }
[data-motion="drag"] .kun-hand-r { display: none !important; }
[data-motion="fall"] .kun-sweat { display: inline !important; }

/* 近い・照れ */
[data-shy="true"] .kun-cheek { opacity: 1; transform: scale(1.35); }

/* ---- 基本アニメーション ---- */
[data-state="working"] .kun-bob { animation: kun-bob 0.6s var(--ease-standard) infinite alternate; }
[data-state="working"] .kun-hand-l { animation: kun-tap 0.3s var(--ease-standard) infinite alternate; }
[data-state="working"] .kun-hand-r { animation: kun-tap 0.3s var(--ease-standard) 0.15s infinite alternate; }
[data-state="working"] .kun-prop-type path { animation: kun-key 1.2s steps(1) infinite; }
[data-state="working"] .k2 { animation-delay: 0.3s; }
[data-state="working"] .k3 { animation-delay: 0.6s; }
[data-state="working"] .k4 { animation-delay: 0.9s; }
:is([data-state="working"], [data-state="relax"]) .eyes-open { animation: kun-blink 4.2s var(--ease-standard) infinite; }
:is([data-state="working"], [data-state="relax"]) .kun-sproutg { animation: kun-sway 1.4s var(--ease-standard) infinite alternate; }
[data-state="relax"] .kun-body { animation: kun-breathe 2.6s var(--ease-standard) infinite alternate; }

[data-state="idle"] .kun-body { animation: kun-breathe 3.2s var(--ease-standard) infinite alternate; }
[data-state="idle"] .kun-sproutg { animation: kun-nod 3.2s var(--ease-standard) infinite alternate; }
[data-state="idle"] .zz1, [data-state="idle"] .zz2 { animation: kun-float 3.2s var(--ease-out) infinite; }
[data-state="idle"] .zz2 { animation-delay: 1.6s; }

[data-state="waiting"] .kun-hand-raise { animation: kun-wave 0.5s var(--ease-standard) infinite alternate; transform-origin: left bottom; }
[data-state="waiting"] .kun-prop-ask { animation: kun-pulse 1s var(--ease-standard) infinite alternate; }
[data-state="waiting"] .kun-bob { animation: kun-hop 1.4s var(--ease-out) infinite; }

[data-state="question"] .kun-hand-raise { animation: kun-wave 0.7s var(--ease-standard) infinite alternate; transform-origin: left bottom; }
[data-state="question"] .kun-prop-ask { animation: kun-swing 1.4s var(--ease-standard) infinite alternate; }
[data-state="question"] .kun-bob { animation: kun-tilt 2.4s var(--ease-standard) infinite alternate; }

[data-state="error"] .kun-bob { animation: kun-shake 1.6s var(--ease-standard) infinite; }
[data-state="error"] .kun-prop-err { animation: kun-flash 0.8s steps(1) infinite; }
[data-state="error"] .kun-sweat { animation: kun-drop 1.6s var(--ease-in) infinite; }
[data-state="error"] .kun-prop-smoke circle { animation: km-smoke 2.4s var(--ease-out) infinite; }
[data-state="error"] .sm2 { animation-delay: 0.8s; }
[data-state="error"] .sm3 { animation-delay: 1.6s; }

[data-state="stale"] .kun-sproutg { animation: kun-wilt 4s var(--ease-standard) infinite alternate; }
[data-state="stale"] .kun-bob { animation: kun-slump 4s var(--ease-standard) infinite alternate; }
[data-state="stale"] .kun-prop-stale path { animation: kun-dots 1.8s steps(1) infinite; }
[data-state="stale"] .dot2 { animation-delay: 0.3s; }
[data-state="stale"] .dot3 { animation-delay: 0.6s; }

[data-state="done"] .kun-sproutg { animation: kun-sway 0.8s var(--ease-standard) infinite alternate; }
[data-state="done"] .kun-bob { animation: kun-bob 0.8s var(--ease-standard) infinite alternate; }
[data-state="done"] .kun-prop-done path { animation: kun-twinkle 1.5s var(--ease-standard) infinite; }
[data-state="done"] .sp2 { animation-delay: 0.5s; }
[data-state="done"] .sp3 { animation-delay: 1s; }

/* 作業別の小物アニメーション */
[data-activity="code"] .kun-prop-laptop :is(.lt-l1, .lt-l2, .lt-l3) { animation: km-code 1.6s steps(1) infinite; }
[data-activity="code"] .lt-l2 { animation-delay: 0.55s; }
[data-activity="code"] .lt-l3 { animation-delay: 1.1s; }
[data-activity="code"] .gl-glint { animation: km-glint 5s var(--ease-standard) infinite; }

[data-state="working"][data-activity="read"] .kun-bob { animation: none; }
[data-state="working"][data-activity="read"] :is(.kun-hand-l, .kun-hand-r) { animation: none; }
[data-activity="read"] .bk-page { transform-origin: left center; animation: km-flip 3.2s var(--ease-standard) infinite; }

[data-activity="terminal"] .tm-cur { animation: kun-flash 0.9s steps(1) infinite; }
[data-activity="terminal"] .tm-out1 { animation: km-code 1.8s steps(1) infinite; }

[data-activity="web"] .kun-prop-web { animation: km-search 2.4s var(--ease-standard) infinite; }

[data-activity="think"] .kun-prop-think :is(.th-d1, .th-d2, .th-d3) { animation: kun-dots 1.5s steps(1) infinite; }
[data-activity="think"] .th-d2 { animation-delay: 0.3s; }
[data-activity="think"] .th-d3 { animation-delay: 0.6s; }
[data-state="working"][data-activity="think"] .kun-bob { animation: kun-tilt 2s var(--ease-standard) infinite alternate; }

[data-activity="delegate"] .kun-prop-clip path:not(.clip-top) { animation: kun-key 1.8s steps(1) infinite; }
[data-activity="delegate"] .c2 { animation-delay: 0.6s; }
[data-activity="delegate"] .c3 { animation-delay: 1.2s; }

/* 音楽: 音符が浮かび、リズムに合わせてノリノリに揺れる */
[data-state="working"][data-activity="music"] .kun-bob { animation: mate-groove 0.65s var(--ease-standard) infinite alternate; }
[data-state="working"][data-activity="music"] .kun-sproutg { animation: kun-sway 0.65s var(--ease-standard) infinite alternate; }
[data-state="working"][data-activity="music"] .kun-hand-l { animation: kun-tap 0.32s var(--ease-standard) infinite alternate; }
[data-state="working"][data-activity="music"] .kun-hand-r { animation: kun-tap 0.32s var(--ease-standard) 0.16s infinite alternate; }
[data-activity="music"] .mn1 { animation: mate-note 1.6s var(--ease-out) infinite; }
[data-activity="music"] .mn2 { animation: mate-note 1.6s var(--ease-out) 0.8s infinite; }

/* ---- デスクトップマスコット専用モーション ---- */
[data-motion="walk"] .kun-bob { animation: mate-walk 0.38s var(--ease-standard) infinite !important; }
[data-motion="walk"] .kun-hand-l { animation: kun-tap 0.22s var(--ease-standard) infinite alternate !important; }
[data-motion="walk"] .kun-hand-r { animation: kun-tap 0.22s var(--ease-standard) 0.11s infinite alternate !important; }
[data-motion="walk"] .kun-sproutg { animation: kun-sway 0.38s var(--ease-standard) infinite alternate !important; }

[data-motion="drag"] .kun-bob { animation: mate-dangle 0.45s var(--ease-standard) infinite alternate !important; transform-origin: center top !important; }
[data-motion="drag"] .kun-hand-raise { animation: kun-wave 0.2s var(--ease-standard) infinite alternate !important; transform-origin: left bottom; }
[data-motion="drag"] .kun-hand-l { animation: kun-tap 0.18s var(--ease-standard) infinite alternate !important; }

[data-motion="fall"] .kun-bob { animation: mate-fall 0.25s var(--ease-out) infinite alternate !important; }
[data-motion="fall"] .kun-sweat { animation: kun-drop 0.8s var(--ease-in) infinite !important; }

[data-motion="sit"] .kun-body { transform: scale(1.04, 0.94) translateY(2px); }

/* ワンショット演出クラス */
.fx-land .kun-wrap { animation: mate-land 340ms var(--ease-spring); }
.fx-poke .kun-wrap { animation: kun-startle 420ms var(--ease-out); }
.fx-cheer .kun-wrap { animation: kun-cheer 720ms var(--ease-out); }
.fx-idea .kun-prop-idea { display: inline !important; animation: km-idea 1.4s var(--ease-out) forwards; }
.fx-type .kun-bob { animation: mate-type-bump 110ms var(--ease-out) !important; }
.fx-type .kun-hand-l { animation: kun-tap 90ms var(--ease-out) 2 alternate !important; }
.fx-type .kun-hand-r { animation: kun-tap 90ms var(--ease-out) 45ms 2 alternate !important; }

@keyframes kun-bob { to { transform: translateY(-1.5px); } }
@keyframes kun-tap { to { transform: rotate(22deg); } }
@keyframes kun-key { 0%, 25% { stroke: var(--accent-text); } 26%, 100% { stroke: var(--text-secondary); } }
@keyframes kun-blink { 0%, 94%, 100% { transform: scaleY(1); } 97% { transform: scaleY(0.1); } }
@keyframes kun-sway { from { transform: rotate(-8deg); } to { transform: rotate(8deg); } }
@keyframes kun-breathe { from { transform: scale(1, 1); } to { transform: scale(1.03, 0.96); } }
@keyframes kun-nod { from { transform: rotate(-4deg); } to { transform: rotate(10deg); } }
@keyframes kun-float { 0% { opacity: 0; transform: translate(0, 2px); } 30% { opacity: 1; } 100% { opacity: 0; transform: translate(2px, -5px); } }
@keyframes kun-wave { from { transform: rotate(-12deg); } to { transform: rotate(10deg); } }
@keyframes kun-pulse { from { transform: scale(1); } to { transform: scale(1.18); } }
@keyframes kun-hop { 0%, 60%, 100% { transform: translateY(0); } 70% { transform: translateY(-3px); } 80% { transform: translateY(0); } }
@keyframes kun-swing { from { transform: rotate(-12deg); } to { transform: rotate(12deg); } }
@keyframes kun-tilt { from { transform: rotate(-5deg); } to { transform: rotate(5deg); } }
@keyframes kun-shake { 0%, 70%, 100% { transform: translateX(0); } 75% { transform: translateX(-2px); } 80% { transform: translateX(2px); } 85% { transform: translateX(-1.5px); } 90% { transform: translateX(1.5px); } }
@keyframes kun-flash { 0%, 50% { opacity: 1; } 51%, 100% { opacity: 0.2; } }
@keyframes kun-drop { 0% { opacity: 0; transform: translateY(-2px); } 20% { opacity: 1; } 100% { opacity: 0; transform: translateY(8px); } }
@keyframes kun-wilt { from { transform: rotate(20deg); } to { transform: rotate(35deg); } }
@keyframes kun-slump { from { transform: rotate(-3deg) translateY(0); } to { transform: rotate(-6deg) translateY(1px); } }
@keyframes kun-dots { 0% { opacity: 0; } 33%, 100% { opacity: 1; } }
@keyframes kun-twinkle { 0%, 100% { opacity: 0; transform: scale(0.4); } 50% { opacity: 1; transform: scale(1); } }
@keyframes km-code { 0% { opacity: 0; } 34%, 100% { opacity: 1; } }
@keyframes km-glint { 0%, 86%, 100% { opacity: 0; } 90%, 94% { opacity: 1; } }
@keyframes km-flip { 0%, 70% { transform: scaleX(1); } 85% { transform: scaleX(-1); opacity: 1; } 86%, 100% { opacity: 0; transform: scaleX(-1); } }
@keyframes km-search { 0% { transform: translate(0, 0); } 25% { transform: translate(-4px, -3px); } 50% { transform: translate(-1px, -6px); } 75% { transform: translate(3px, -3px); } 100% { transform: translate(0, 0); } }
@keyframes kun-startle { 0% { transform: none; } 25% { transform: translateY(-8px) scale(0.95, 1.07); } 55% { transform: translateY(0) scale(1.06, 0.94); } 100% { transform: none; } }
@keyframes kun-cheer { 0%, 100% { transform: none; } 25% { transform: translateY(-10px) rotate(-7deg); } 55% { transform: translateY(-3px) rotate(7deg); } 80% { transform: translateY(-6px) rotate(-3deg); } }
@keyframes km-idea { 0% { opacity: 0; transform: translateY(4px) scale(0.8); } 20%, 70% { opacity: 1; transform: none; } 100% { opacity: 0; transform: translateY(-3px); } }
@keyframes km-smoke { 0% { opacity: 0; transform: translateY(3px) scale(0.6); } 30% { opacity: 0.9; } 100% { opacity: 0; transform: translateY(-6px) scale(1.2); } }

@keyframes mate-walk {
  0%, 100% { transform: translateY(0) rotate(-3deg); }
  50% { transform: translateY(-4.5px) rotate(3deg); }
}
@keyframes mate-dangle {
  from { transform: rotate(-9deg) scale(0.96, 1.06); }
  to { transform: rotate(9deg) scale(0.96, 1.06); }
}
@keyframes mate-fall {
  from { transform: scale(0.93, 1.08) rotate(-3deg); }
  to { transform: scale(0.95, 1.06) rotate(3deg); }
}
@keyframes mate-land {
  0% { transform: scale(1.18, 0.78); }
  55% { transform: scale(0.95, 1.06); }
  100% { transform: none; }
}
@keyframes mate-type-bump {
  0% { transform: translateY(0) scale(1, 1); }
  50% { transform: translateY(-2.2px) scale(1.03, 0.97); }
  100% { transform: translateY(0) scale(1, 1); }
}
@keyframes mate-groove {
  from { transform: translateY(0) rotate(-6deg) scale(1.02, 0.97); }
  to { transform: translateY(-3px) rotate(6deg) scale(0.98, 1.03); }
}
@keyframes mate-note {
  0% { opacity: 0; transform: translate(0, 3px) scale(0.75); }
  25% { opacity: 1; }
  100% { opacity: 0; transform: translate(4px, -9px) scale(1.05); }
}
</style>
</head>
<body>
<div id="stage" class="stage" data-state="relax" data-activity="think" data-motion="stand" data-facing="right">
  <div id="bubble" class="bubble" data-tone="normal"></div>
  <div class="kun-wrap">
    <div class="kun-flip">
      <svg class="kun" viewBox="0 0 64 64" aria-hidden="true">
        <g class="kun-bob">
          <g class="kun-sproutg">
            <path class="kun-sprout" d="M32 15c0-5 3-8 8-8-1 5-4 8-8 8Zm0 0c0-4-2.5-6.5-6.5-6.5.5 4 3 6.5 6.5 6.5Z"/>
            <path class="kun-stem" d="M32 15v4"/>
          </g>
          <ellipse class="kun-body" cx="32" cy="38" rx="20" ry="18"/>
          <g class="kun-face">
            <g class="kun-eyes-track">
              <g class="eyes-open"><circle cx="25" cy="36" r="2.6"/><circle cx="39" cy="36" r="2.6"/></g>
              <g class="eyes-up"><circle cx="25.5" cy="34.5" r="2.6"/><circle cx="39.5" cy="34.5" r="2.6"/></g>
            </g>
            <g class="eyes-closed"><path d="M22 36.5q3 2.5 6 0M36 36.5q3 2.5 6 0"/></g>
            <g class="eyes-happy"><path d="M22 37q3-3.5 6 0M36 37q3-3.5 6 0"/></g>
            <g class="eyes-x"><path d="m22.5 33.5 5 5m0-5-5 5M36.5 33.5l5 5m0-5-5 5"/></g>
            <g class="eyes-flat"><path d="M22 36h6M36 36h6"/></g>
            <path class="mouth-smile" d="M29 43q3 2.5 6 0"/>
            <path class="mouth-o" d="M32 45.5a1.8 2.2 0 1 0 0-.1Z"/>
            <path class="mouth-wave" d="M28 44q1.5-1.5 3 0t3 0 3 0"/>
            <path class="mouth-flat" d="M29.5 44h5"/>
            <circle class="kun-cheek" cx="20" cy="41" r="2.2"/><circle class="kun-cheek" cx="44" cy="41" r="2.2"/>
            <g class="kun-glasses">
              <circle cx="25" cy="36" r="5"/><circle cx="39" cy="36" r="5"/>
              <path d="M30 35.5q2-1.5 4 0M20 35l-7.5-2M44 35l7.5-2"/>
              <path class="gl-glint" d="M22.5 33.5l2-1.5M36.5 33.5l2-1.5"/>
            </g>
          </g>
          <path class="kun-hand-l" d="M13 42q-4 1-4 4"/>
          <path class="kun-hand-r" d="M51 42q4 1 4 4"/>
          <path class="kun-hand-raise" d="M50 34q5-4 6-11"/>
          <path class="kun-sweat" d="M49 25q2 3 0 4.5-2-1.5 0-4.5Z"/>
        </g>
        <g class="kun-prop-type">
          <rect x="20" y="53" width="24" height="6" rx="1.5"/>
          <path class="k1" d="M24 56h2"/><path class="k2" d="M29 56h2"/><path class="k3" d="M34 56h2"/><path class="k4" d="M39 56h1"/>
        </g>
        <g class="kun-prop-ask"><circle cx="56" cy="14" r="7"/><path d="M53.8 12.2q.4-2.4 2.4-2.4t2.2 2q0 1.6-2.2 2.4v1.2M56.2 18.4h.01"/></g>
        <g class="kun-prop-zz"><path class="zz1" d="M47 13h5l-5 5h5"/><path class="zz2" d="M54 6h3.5L54 9.5h3.5"/></g>
        <g class="kun-prop-err"><path d="M53 8v8M53 20h.01"/></g>
        <g class="kun-prop-done"><path class="sp1" d="M12 14v4M10 16h4"/><path class="sp2" d="M52 10v4M50 12h4"/><path class="sp3" d="M8 30v3M6.5 31.5h3"/></g>
        <g class="kun-prop-laptop">
          <rect class="lt-screen" x="21" y="43" width="22" height="13" rx="1.5"/>
          <path class="lt-l1" d="M24.5 47h7"/><path class="lt-l2" d="M27 50h9"/><path class="lt-l3" d="M27 53h5"/>
          <path class="lt-base" d="M17 60h30l-3-4H20Z"/>
        </g>
        <g class="kun-prop-book">
          <path class="bk-cover" d="M32 51q-6.5-3-14-1.5v10q7.5-1.5 14 1.5 6.5-3 14-1.5v-10q-7.5-1.5-14 1.5Z"/>
          <path class="bk-spine" d="M32 51v10"/>
          <path class="bk-page" d="M32 51q4.5-2 10-1.5v9q-5.5-.5-10 1.5Z"/>
        </g>
        <g class="kun-prop-term">
          <rect class="tm-screen" x="41" y="38" width="20" height="15" rx="2"/>
          <path class="tm-prompt" d="m44 42.5 2.5 2-2.5 2"/><path class="tm-cur" d="M48 46.5h3.5"/>
          <path class="tm-out1" d="M44 49.5h9"/>
          <path class="tm-stand" d="M51 53v4M47 57h8"/>
        </g>
        <g class="kun-prop-web"><circle class="wb-lens" cx="48" cy="45" r="5.5"/><path class="wb-handle" d="m52 49 5 5"/></g>
        <g class="kun-prop-think">
          <path class="th-bubble" d="M44 4h13a4 4 0 0 1 4 4v5a4 4 0 0 1-4 4h-7l-4 3v-3h-2a4 4 0 0 1-4-4V8a4 4 0 0 1 4-4Z"/>
          <path class="th-d1" d="M46.5 10.5h.01"/><path class="th-d2" d="M50.5 10.5h.01"/><path class="th-d3" d="M54.5 10.5h.01"/>
        </g>
        <g class="kun-prop-clip"><rect x="43" y="44" width="15" height="18" rx="2"/><path class="clip-top" d="M47.5 44v-1.5h6V44"/><path class="c1" d="M46.5 50h8"/><path class="c2" d="M46.5 54h8"/><path class="c3" d="M46.5 58h5"/></g>
        <g class="kun-prop-idea"><path class="id-bulb" d="M54 3a5 5 0 0 0-3 9v2h6v-2a5 5 0 0 0-3-9Z"/><path class="id-base" d="M51.5 16.5h5"/><path class="id-ray" d="M46 5l-2-1.5M47 10.5h-2.5M62 5l2-1.5M61 10.5h2.5"/></g>
        <g class="kun-prop-smoke"><circle class="sm1" cx="12" cy="22" r="3"/><circle class="sm2" cx="8" cy="15" r="2.4"/><circle class="sm3" cx="13" cy="9" r="1.8"/></g>
        <g class="kun-prop-stale"><path class="dot1" d="M46 18h.01"/><path class="dot2" d="M50 18h.01"/><path class="dot3" d="M54 18h.01"/></g>
        <g class="kun-prop-music">
          <g class="mn1"><circle cx="48" cy="18" r="2.2"/><path d="M50.2 18v-8l5-1.5v7.5"/><circle cx="53" cy="16" r="2.2"/></g>
          <g class="mn2"><circle cx="13" cy="18" r="2"/><path d="M15 18v-7l3.5-1"/></g>
        </g>
      </svg>
    </div>
  </div>
</div>
<script>
(() => {
  const stage = document.getElementById('stage');
  const bubble = document.getElementById('bubble');
  let bubbleTimer = null;
  let typeTimer = null;

  window.mate = {
    setState(state, activity, motion, facing, shy) {
      if (state) stage.dataset.state = state;
      if (activity) stage.dataset.activity = activity;
      if (motion) stage.dataset.motion = motion;
      if (facing) stage.dataset.facing = facing;
      stage.dataset.shy = shy ? 'true' : 'false';
    },
    setEye(dx, dy) {
      // 反転時は X 軸も反転して画面上のカーソル方向と一致させる
      const flip = stage.dataset.facing === 'left' ? -1 : 1;
      document.documentElement.style.setProperty('--eye-x', (dx * flip).toFixed(2) + 'px');
      document.documentElement.style.setProperty('--eye-y', dy.toFixed(2) + 'px');
    },
    setAccent(accent) {
      document.documentElement.dataset.accent = accent;
    },
    setSize(px) {
      document.documentElement.style.setProperty('--kun-size', px + 'px');
    },
    triggerFx(name, durationMs = 700) {
      const cls = 'fx-' + name;
      stage.classList.remove(cls);
      void stage.offsetWidth;
      stage.classList.add(cls);
      setTimeout(() => stage.classList.remove(cls), durationMs);
    },
    typingPulse() {
      stage.classList.remove('fx-type');
      void stage.offsetWidth;
      stage.classList.add('fx-type');
      clearTimeout(typeTimer);
      typeTimer = setTimeout(() => stage.classList.remove('fx-type'), 150);
    },
    showBubble(text, tone = 'normal', durationMs = 2600) {
      if (!text) {
        bubble.classList.remove('show');
        return;
      }
      bubble.textContent = text;
      bubble.dataset.tone = tone;
      bubble.classList.add('show');
      clearTimeout(bubbleTimer);
      bubbleTimer = setTimeout(() => bubble.classList.remove('show'), durationMs);
    }
  };
})();
</script>
</body>
</html>
"""#
}
