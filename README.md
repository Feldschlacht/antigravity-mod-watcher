# Antigravity Mod Watcher

[English](docs/README_EN.md)

Antigravity 2.xの公式アップデートに伴う`app.asar`の初期化をバックグラウンドで常駐監視し、導入済みの複数Modを自動で直列再パッチする見張り役ツールです。

- ダウンロード: [antigravity-mod-watcher-main.zip](https://github.com/Feldschlacht/antigravity-mod-watcher/archive/refs/heads/main.zip)

## 監視・自動パッチ対象のMod
以下のうち、環境内に存在するModを自動で検出して直列適用します。

1. **日本語化Mod([antigravity-ja](https://note.com/cozy_auklet6005/n/n31d619524bcc))**
   - kimura様作の日本語化Modです。既定のインストール先(`%LOCALAPPDATA%\antigravity-ja\patcher.js`)を自動検出します。
2. **クォータHUD([antigravity-quota-hud](https://github.com/Feldschlacht/antigravity-quota-hud))**
   - 本フォルダと同じ親フォルダ内に配置された`antigravity-quota-hud`(または`antigravity-quota-hud-main`)を自動検出します。
3. **コンテキストHUD([antigravity-context-hud](https://github.com/Feldschlacht/antigravity-context-hud))**
   - 本フォルダと同じ親フォルダ内に配置された`antigravity-context-hud`(または`antigravity-context-hud-main`)を自動検出します。

### 推奨フォルダ配置
```text
<任意の親フォルダ>/
├── antigravity-mod-watcher/   (または -main)
├── antigravity-quota-hud/     (または -main)
└── antigravity-context-hud/   (または -main)
```

## 主な仕様
- **タスクスケジューラ常駐とタスクトレイ表示**:
  - Windowsタスクスケジューラ(`AntigravityModWatcher`、ログオン時＋5分おきの死活監視、UAC不要)でバックグラウンド常駐します。
  - タスクトレイに状態別ドットアイコン(緑: 全Mod適用済み / 黄: 待機・適用中 / 赤: エラー)を表示し、右クリックから`watcher.log`の閲覧や手動終了ができます。
- **アップデート後の自動再適用**:
  - 公式アップデート直後にModが外れた状態でAntigravityが起動した場合、自動で一度終了してModを当て直し、Antigravityを再起動します。
  - 作業中(起動から2分以上経過している場合)は自動で終了せず、手動で閉じるまで待機してからModを再適用します。
- **環境非依存の実行フォールバック**:
  - Node.jsが未導入の環境でも、本体側の`Antigravity.exe`(`ELECTRON_RUN_AS_NODE=1`)を自動で流用して各Modのパッチャーを実行します。
- **二重起動防止とキャッシュ監視**:
  - `Local\AntigravityModWatcher`ミューテックスで二重起動を防ぎ、適用済み状態では`app.asar`のサイズ・更新時刻・Modバージョンが変わらない限りディスク読み込みをスキップします。

## 使い方
- **常駐登録・起動**: `install-watcher.bat`を実行します(タスクスケジューラへ登録し、即時起動します)。
- **常駐解除・停止**: `uninstall-watcher.bat`を実行します。
- **手動起動/停止**: `start-watcher.bat`/`stop-watcher.bat`を実行します。

## ログとバックアップ
- 動作ログは同フォルダ内の`watcher.log`に記録されます(512KB超で自動ローテーション)。
- 公式アップデート検知時にバニラ状態の`app.asar`を検出した場合、`backup/`フォルダへ自動で原本バックアップを保存します。

## 謝辞
Electronの`app.asar`への安全なパッチ手法および常駐監視の着想について、kimura様によるAntigravity日本語化Modの解説記事から知見をいただきました。感謝申し上げます。
- 参考: https://note.com/cozy_auklet6005/n/n31d619524bcc
