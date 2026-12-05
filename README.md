# fatMate

[claude-room](https://github.com/fatcorn753/claude-room) のオリジナルキャラクターを、Desktop Mate のように macOS のデスクトップ上で自由に動き回らせる軽量ネイティブ常駐アプリです。

*A lightweight macOS desktop mascot app bringing the original sprout character from [claude-room](https://github.com/fatcorn753/claude-room) onto your desktop. Built with Swift (AppKit + WKWebView) with zero external dependencies.*

![fatMate がウィンドウの上でコーディングし、飛び降りてバウンドし、デスクトップを歩いて調べものをする様子](docs/demo.gif)

## 特徴

- **デスクトップを自由に動き回る**
  - 背景透明・枠なし・最前面・クリックスルー対応（キャラ周辺の余白は背後のウィンドウへ透過）
  - 自律歩行・休憩・画面端での折り返し
  - **ドラッグ＆ドロップでつまみ上げ・投げ落とし**：高い場所から落とすと落下速度に応じて大きくバウンドし、低い場所から離すとそのまま着地します
  - **クリック／ダブルクリック反応**：つつくと驚いて跳ね、ダブルクリックで喜びます
- **わんぱく（あそぶ）モード**
  - 上からツタが 3 本降りてきてターザンのようにスイング＆飛び移り
  - ミニ階段を登って大ジャンプ、トランポリンで連続ハイジャンプ、ボール追いかけっこなどデスクトップ上で自由に遊びます（遊び道具はすべてクリックスルーなので作業の邪魔になりません）
- **ウィンドウの上に乗る（Window Perch）**
  - ドラッグ中に着地できるウィンドウの上端が白いラインでハイライトされます
  - 落下中や自律ジャンプで他アプリのウィンドウ上端（タイトルバーのフチ）に着地しておすわり
  - 乗っているウィンドウを動かすと一緒についてきます（閉じたり最小化すると下に降ります）
- **ユーザーの動きに合わせる**
  - **視線追従**：マウスカーソルを黒目で追い、近づくとほっぺが赤くなります
  - **カーソルおいかけモード**：カーソルに向かってトコトコ追いかけてきます
  - **タイピング連動**：キーボード入力のリズムに合わせて手と体がカタカタ動きます（アクセシビリティ権限が必要）
  - **音楽再生連動**：Apple Music / Spotify 再生中にリラックスしていると音符を出してリズムに乗ります
- **ユーザーがしていることに合わせて持ち物が変わる**
  - エディタ（VS Code / Cursor / Antigravity / Xcode 等）→ メガネ＋ノート PC
  - ターミナル（Terminal / iTerm2 / Ghostty / Warp 等）→ ターミナル
  - ブラウザ（Safari / Chrome / Arc 等）→ 虫眼鏡で調べもの
  - PDF・ノート系（Preview / Obsidian / Notion 等）→ 本を読んでページめくり
  - 一定時間（約 25 秒）経つ・操作が 12 秒止まると小物をしまってリラックス、無操作が続くと居眠り（Zzz）。深夜（22時〜5時）は眠くなりやすく、時間帯に応じて挨拶や反応も変わります
- **Claude Code 連動（サブエージェント増殖対応）**
  - `~/.claude/sessions/*.json` と会話ログ末尾、および `~/.claude-room/pending/`（[claude-room](https://github.com/fatcorn753/claude-room) の hooks）を読み取り、作業中・承認待ち・質問待ち・エラーに自動反応します
  - サブエージェントが起動している間は小さい仲間がデスクトップに増えて寄り添い、終わると喜んで帰ります（書き込み・外部送信は一切行いません）

## 動作要件

- macOS 13.0 以降（Apple Silicon / Intel 両対応）
- Xcode Command Line Tools（`swiftc`）

## ビルドと起動

```bash
git clone https://github.com/fatcorn753/fatMate.git
cd fatMate
./build.sh release --run
```

ビルドされた `build/fatMate.app` は `/Applications` へコピーして通常のアプリと同様に起動できます。

## 操作

- **左クリック**：つつく
- **ダブルクリック**：喜ぶ
- **ドラッグ＆ドロップ**：つまみ上げて移動・投げ落とし・ウィンドウの上に乗せる
- **右クリック** または **メニューバーの葉アイコン**：
  - うごきモード切替（じゆう／カーソルおいかけ／おすわり／おやすみ）
  - 各種連動機能の ON/OFF（アクティブアプリ連動／ウィンドウの上に乗る／タイピング連動／Claude Code 連動）
  - サイズ変更（小・中・大）／カラーテーマ変更（苔・琥珀）
  - 画面中央に呼び戻す／終了

### タイピング連動の権限について

タイピング連動を使う場合のみ、macOS のアクセシビリティ権限が必要です。メニューバーの「アクセシビリティ設定を開く…」から `fatMate` を許可してください。権限なしでも、その他の機能（移動・視線追従・アプリ連動・ウィンドウ着地・Claude Code 連動）はすべて動作します。

## ライセンスと注意

[MIT License](LICENSE)

Anthropic の公式ツールではありません。キャラクターは [claude-room](https://github.com/fatcorn753/claude-room) のために描かれたオリジナルキャラクターです。
