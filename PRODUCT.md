# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack
Blood 0.0.23（コア、一覧、Windows アプリ、サーバーの検証）。描画は `ui` / `ui.app` / `ui.android`、部品は `ui.kit`。OS 固有の入口だけ C と Java。同期は Cloudflare Workers + D1。

## Users
Windows PC と Android スマホを1人で使う人。別の作業の途中で思いついたことを、忘れる前に書き留める。

## Product Purpose
思いつきを一瞬で書き、あとで見返す。チャットアプリの自分用チャンネルに書き捨てる使い方の置き換え。成功は、書くまでの手間がそれより明らかに少なく、書いたものが消えないこと。

## Positioning
分類も期限も聞かない。開く、打つ、Enter で終わる。

## Operating Context
- ほとんどのメモは20文字以下の短い言葉。URL だけのメモも多い。
- Windows は Alt+N で入力欄、Alt+Shift+N で一覧。
- Android はクイック設定タイル、ウィジェット、アイコン長押し、共有メニューから書く。

## Capabilities and Constraints
- 端末に書き終えてから画面を閉じる。同期は裏で行い、圏外でも書ける。
- 一覧は未完了、URL、完了、過去ログの4つ。検索、完了、削除と取り消し、リンクを開く。
- タグ、期限、通知、画像は持たない（画像は後の候補）。
- Windows のアイコンは文字で代用されるため、記号の見え方は実機で確かめる。

## Brand Commitments
- 名前は sokki（速記から）。
- 使わないもの: 無意味な青紫ネオン、多色グラデーション、カードの入れ子、Material 3 の既定のまま、過度な影と装飾バッジ。アクセントは重要な1点だけ。

## Evidence on Hand
画面例とテストには架空のメモだけを使う。

## Product Principles
1. 書く速さを何より優先する。見た目のために入力欄の表示を1フレームも遅らせない。
2. 書いたものを失わない。失敗は隠さず、下書きを残す。
3. 聞かない。分類や設定を書く前に求めない。

## Accessibility & Inclusion
キーボードだけで書いて閉じられること。動きを減らす OS 設定に従うこと。
