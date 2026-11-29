# ユーザー別保存先への変更（2026-11-29）

ユーザー指定の保存先は `%USERPROFILE%\Downloads\Mobile Devices`。
公開資料・スクリプトには実Windowsユーザー名を埋め込まない。
専用データはこの下の `ArchBtrfs-Vhdx` に分離する案で、既存ファイルを上書きしない。
既存のLab登録、元raw、変換済みVHDXは現時点で移動・コピーしていない。

## 確認したこと

- 指定フォルダーはローカルC:のNTFS上にある通常ディレクトリで、reparse pointではなかった。
- ユーザーがDownloadsと指定フォルダーを変更できる。子フォルダーのACLだけを保護しても、
  ユーザーが親を名前変更して同名の別ディレクトリを作る経路は残る。
- 固定pathを使う昇格接続taskには、参照先のすり替えを防ぐ設計が引き続き必要。

## 検討中の二案（ユーザー回答待ち）

1. VHDXは指定先、task用の固定参照は管理者所有の保護領域に置く。
   同じNTFS volume内のhard linkなら同じファイル実体を指すため、データの二重コピーを避けられる。
   ユーザー別に保護参照・metadata・task名を分け、Windows SIDとの対応を照合する必要がある。
   **WSL attachでの成立と通常tokenのACLは未検証。採用確定ではない。**
2. 指定先だけを使い、接続が必要な際に本人のUAC承認を受ける。
   永続的な昇格taskにユーザーが置換できるpathを渡さない構成。
   通常起動をUACなしにする目標との違いを明示する。

[Microsoftのhard link仕様](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/fsutil-hardlink)
では、複数のディレクトリエントリーから同じファイルを参照する。
実体の削除には全リンクの解除が必要なので、採用する場合は撤去・移動手順にも両方の参照を含める。

`tests/hardlink-identity.Tests.ps1 -Apply` をWindowsで実行した。
新規の小さな一時ファイルだけを使い、共有データの変更と親フォルダー置換後の参照維持がPASS。
VHDX/WSL/ACLを変更する試験ではなく、attachや権限の証明には代用しない。

`tests/actions-hardlink.ps1` には、独立GitHub-hosted runnerの新規コピーだけで、
NTFS file IDの一致、ユーザー側親pathの置換、固定hard linkからの実VHDX attach、
Arch起動・新規session、救援・detach、原本VHDX/rawのhash保全を測る実験を用意した。
ローカル実行は拒否する。保護領域や永続taskはこの実験では作らず、権限の証明と分ける。

## 作業の停止点

ProgramDataへの旧「VHDX保護コピー＋固定task」登録は、自動承認レビューに2回拒否された。
理由は「その対象への明示承認を信頼できるユーザー発言から確認できない」。
追加の確認に対してユーザーが上記の別保存先を指定したため、旧案を再実行しない。
ローカルの実験07/09には適用停止ガードを追加した。実際の保護store/taskはまだ作成していない。
新案の対象と権限変更について回答を得て、実機試行を成功させてからsetupへ統合する。

## 保存先と独立して進めた処理

実機成功済みfixtureを `scripts/mount.archbtrfs-vhdx` に抽出。
`mount.archbtrfs` は明示的なVHDX modeの時だけこれを呼び、従来loop経路を残す。
`Enable-VhdxMode.sh` はDebian救援・activation無効状態でhelper/settingsをbackupし、
子helperとdispatcherの配置後にmodeを有効化する。再実行時はbackupと内容を照合する。
対象不一致・disabled marker・mode不在・disk不在・不正deviceの先行テストを実施済み。
抽出版の実WSL検証は新しいActions runで行い、結果が出るまでは従来fixtureの成功と区別する。
