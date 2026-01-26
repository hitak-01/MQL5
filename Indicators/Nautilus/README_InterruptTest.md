# NautilusMA_DualTF_InterruptTest - 通信断シミュレーションテスト

## 目的

`NautilusMA_DualTF_InterruptTest.mq5` は、既存の `NautilusMA_DualTF.mq5` を**変更せずに**、通信断・再接続による時間的非連続性をシミュレートするためのテストインジケーターです。

## 既存ファイルへの影響

✅ **既存ファイルは一切変更していません**

- `NautilusMA_DualTF.mq5` - 変更なし
- その他の Include ファイル - 変更なし

## 動作原理

### 通常の動作

```
OnCalculate → handle_tick() → Indicator 更新 → Buffer 更新
     ↓              ↓              ↓              ↓
   毎回          毎回          毎回          毎回
```

### テスト時の動作

```
OnCalculate → [判定] → handle_tick() → Indicator 更新 → Buffer 更新
     ↓           ↓           ↓              ↓              ↓
   毎回      条件次第    間引かれる      間引かれる      間引かれる
                ↓
            SKIPPED (ログ出力のみ)
```

## テストパラメータ

### 1. `InpSkipPattern` (デフォルト: 3)

**N回に1回だけ HandleTick を実行**

- `InpSkipPattern = 1` → 毎回実行 (通常動作)
- `InpSkipPattern = 3` → 3回に1回実行 (2回スキップ)
- `InpSkipPattern = 10` → 10回に1回実行 (9回スキップ)

**使用例:**

```
OnCalculate #1 → SKIPPED
OnCalculate #2 → SKIPPED  
OnCalculate #3 → EXECUTED ✓
OnCalculate #4 → SKIPPED
OnCalculate #5 → SKIPPED
OnCalculate #6 → EXECUTED ✓
```

### 2. `InpMinSkipMs` (デフォルト: 5000ms = 5秒)

**最小スキップ時間 - この時間を超えたら必ず実行**

通信断が長時間続いた場合の再接続をシミュレート。
パターンスキップよりも優先されます。

**使用例:**

```
InpSkipPattern = 10 (10回に1回)
InpMinSkipMs = 5000 (5秒)

→ 通常は10回に1回だが、5秒経過したら強制実行
```

### 3. `InpEnableRandomSkip` (デフォルト: false)

**ランダムスキップモードを有効化**

- `true` → 30%の確率で実行 (不規則な通信断をシミュレート)
- `false` → パターンスキップモードを使用

## テストシナリオ

### シナリオ1: 定期的な短時間通信断

```
InpSkipPattern = 3
InpMinSkipMs = 5000
InpEnableRandomSkip = false
```

**期待される動作:**

- 3回に1回 HandleTick が実行される
- SMA 計算が間引かれる
- バッファ更新も間引かれる

### シナリオ2: 長時間通信断からの復帰

```
InpSkipPattern = 100
InpMinSkipMs = 3000
InpEnableRandomSkip = false
```

**期待される動作:**

- 通常は100回に1回しか実行されない
- しかし3秒経過したら強制的に実行される
- 長時間の通信断後の再接続をシミュレート

### シナリオ3: 不規則な通信断

```
InpSkipPattern = 任意 (使用されない)
InpMinSkipMs = 10000
InpEnableRandomSkip = true
```

**期待される動作:**

- 30%の確率でランダムに実行
- 実際のネットワーク不安定状態に近い
- ただし10秒経過したら必ず実行

## ログ出力

インジケーターは詳細なログを出力します:

```
[InterruptTest] OnInit for EURUSD, HTF=H1
[InterruptTest] Skip Pattern=3, MinSkipMs=5000, RandomSkip=OFF
[InterruptTest] First execution - HandleTick EXECUTED
[InterruptTest] Pattern skip (tick #2 / 3) - HandleTick SKIPPED
[InterruptTest] Pattern skip (tick #3 / 3) - HandleTick SKIPPED
[InterruptTest] Pattern execution (tick #4 / 3) - HandleTick EXECUTED
[InterruptTest] Forced execution after 5234 ms - HandleTick EXECUTED
```

## 検証ポイント

このテストで確認すべき項目:

### ✅ 正常系

1. **SMA 計算の継続性**
   - HandleTick がスキップされても、次回実行時に正しく計算されるか

2. **バッファの整合性**
   - 間引かれた期間のバッファ値が正しく更新されるか

3. **タイムフレーム間の同期**
   - Base TF と Higher TF の SMA が正しく同期するか

### ⚠️ 異常系

1. **長時間スキップ後の復帰**
   - 大量のバーが溜まった状態で HandleTick が実行されたときの挙動

2. **メモリリーク**
   - スキップ中にメッセージがキューに溜まり続けないか

3. **計算精度**
   - 間引かれた計算が最終的に正しい値に収束するか

## 使用方法

1. **コンパイル**

   ```
   MetaEditor で NautilusMA_DualTF_InterruptTest.mq5 を開く
   → F7 でコンパイル
   ```

2. **チャートに適用**

   ```
   チャートを開く
   → ナビゲーターから "NautilusMA_DualTF_InterruptTest" をドラッグ
   → パラメータを設定
   → OK
   ```

3. **ログ監視**

   ```
   ターミナル → エキスパート タブ
   → [InterruptTest] で始まるログを確認
   ```

4. **視覚的確認**
   - チャート上の SMA ラインが途切れ途切れに更新されることを確認
   - Base TF (青) と Higher TF (赤点線) の両方を観察

## 元のインジケーターとの比較

| 項目 | NautilusMA_DualTF.mq5 | InterruptTest.mq5 |
|------|----------------------|-------------------|
| 既存ファイル変更 | - | ❌ なし |
| HandleTick 実行 | 毎回 | 条件付き |
| ログ出力 | 最小限 | 詳細 |
| テスト用途 | 通常動作確認 | 通信断シミュレート |

## 注意事項

1. **本番環境では使用しないでください**
   - これはテスト専用のインジケーターです

2. **パフォーマンス**
   - 詳細なログ出力により、通常より遅くなる可能性があります

3. **リアルタイム性**
   - HandleTick をスキップするため、リアルタイムの値は表示されません

## トラブルシューティング

### Q: HandleTick が全く実行されない

A: `InpMinSkipMs` を短くしてください (例: 1000ms)

### Q: ログが出力されない

A: ターミナルの「エキスパート」タブを確認してください

### Q: SMA が表示されない

A: `InpSkipPattern` を 1 に設定して通常動作を確認してください

## 次のステップ

このテストで問題が見つかった場合:

1. **ログを保存**
   - エキスパートタブを右クリック → 保存

2. **再現手順を記録**
   - 使用したパラメータ
   - 発生した現象
   - 期待された動作

3. **既存コードの修正提案**
   - このテストは既存ファイルを変更していないため
   - 問題が確認されたら、元の `NautilusMA_DualTF.mq5` や
   - Include ファイルの修正を検討
