#!/bin/bash
# 测试各语音对空格/中英混合的处理能力

RATE=200
TEXT_ZH="今天是个好天气，适合出门散步。"
TEXT_EN="Hello world, this is a test sentence."
TEXT_MIX="今天有个 meeting，大概 3 点开始。"

speak() {
    local voice="$1"
    local text="$2"
    echo "  [${voice:-系统默认}] $text"
    if [[ -z "$voice" ]]; then
        say -r $RATE "$text"
    else
        say -v "$voice" -r $RATE "$text"
    fi
}

echo "=== 1. 系统默认语音 ==="
speak "" "$TEXT_ZH"
speak "" "$TEXT_EN"
speak "" "$TEXT_MIX"

echo ""
echo "=== 2. 列出所有可用中文语音 ==="
say -v "?" | grep -i "zh\|Chinese\|Mandarin\|Sinji\|Tingting\|Meijia\|Lili"

echo ""
echo "=== 3. 测试 Sinji (普通话) ==="
speak "Sinji" "$TEXT_ZH"
speak "Sinji" "$TEXT_EN"
speak "Sinji" "$TEXT_MIX"

echo ""
echo "=== 4. 测试 Tingting (普通话) ==="
speak "Tingting" "$TEXT_ZH"
speak "Tingting" "$TEXT_EN"
speak "Tingting" "$TEXT_MIX"

echo ""
echo "=== 5. 尝试 Meijia (Enhanced，若可用) ==="
speak "Meijia" "$TEXT_ZH"
speak "Meijia" "$TEXT_EN"
speak "Meijia" "$TEXT_MIX"

echo ""
echo "=== 6. 不使用 -r，测试默认速率 ==="
echo "  [默认速率]"
say "$TEXT_MIX"
