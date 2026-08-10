#!/bin/bash
# 一次性初始化签名环境：自签证书 + 独立钥匙串（空密码，全程无需用户密码）
# 幂等：证书已存在则跳过
set -euo pipefail
cd "$(dirname "$0")/.."

KC=".signing/build.keychain"
CERT_CN="DockMinimizer Dev"

# 证书已存在则直接复用
if security find-certificate -c "$CERT_CN" >/dev/null 2>&1; then
    echo "证书已存在，复用"
    exit 0
fi

mkdir -p .signing
rm -f "$KC"

echo "==> 生成自签证书（30 年有效期）"
openssl req -x509 -newkey rsa:2048 -sha256 -days 10950 -nodes \
    -keyout /tmp/dm_key.pem -out /tmp/dm_cert.pem \
    -subj "/CN=$CERT_CN/O=DockMinimizer" 2>/dev/null
# 转成 codesign 需要的格式：p12
openssl pkcs12 -export \
    -inkey /tmp/dm_key.pem -in /tmp/dm_cert.pem \
    -out /tmp/dm.p12 -passout pass:"x" 2>/dev/null

echo "==> 创建独立钥匙串（密码 x，仅本机）"
security create-keychain -p "x" "$KC"
security unlock-keychain -p "x" "$KC"
security import /tmp/dm.p12 -k "$KC" -P "x" -T /usr/bin/codesign 2>/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "x" "$KC" >/dev/null 2>&1
security unlock-keychain -p "x" "$KC"
rm -f /tmp/dm_key.pem /tmp/dm_cert.pem /tmp/dm.p12

echo "==> 签名环境就绪"
