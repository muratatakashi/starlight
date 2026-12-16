// App ターゲットが依存クライアントの `liveValue` を定義できるように、`Dependencies` を再公開する（ADR 0017）
//
// App ターゲットは TCA を import しない。`DependencyKey` に準拠させるのに要る `Dependencies` だけを、ここから見せる
@_exported import Dependencies
