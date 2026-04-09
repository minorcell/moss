#!/bin/bash
# 专项测试：哪个中文语音能正确朗读含空格的中英混合句子
# 逐个语音朗读同一句话，找出最佳选择

RATE=180
TEXT="今天有个 meeting，大概 3 点开始，在 Zoom 上。"

VOICES=(
    "Tingting"
    "Sinji"
    "Meijia"
    "Flo (中文（中国大陆）)"
    "Reed (中文（中国大陆）)"
    "Rocko (中文（中国大陆）)"
    "Sandy (中文（中国大陆）)"
    "Shelley (中文（中国大陆）)"
)

echo "测试句子：$TEXT"
echo "（每句朗读完再按 Enter 继续）"
echo ""

for voice in "${VOICES[@]}"; do
    echo -n "[$voice] 朗读中... "
    say -v "$voice" -r $RATE "$TEXT"
    echo "完成"
    read -p "  → 效果如何？(好/差/跳过) " result
    echo ""
done

echo "完成所有测试。"
