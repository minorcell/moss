#!/bin/bash
# 流式模拟测试：逐字符喂入，检测句末标点后触发 say
# 模拟 LLM token 流 → 分句 → 朗读的完整链路

RATE=200
BUFFER=""

speak_and_clear() {
    local text="$1"
    echo "[说] $text"
    say -r $RATE "$text" &
    SPEAK_PID=$!
    wait $SPEAK_PID
}

# 检测缓冲区中是否有完整句子，有则取出朗读，余下的留缓冲
flush_sentences() {
    while true; do
        # 匹配中文句末 或 英文句末（后跟空格或结尾）
        if [[ "$BUFFER" =~ ^(.*[。！？…]|.*[.!?][[:space:]])(.*)$ ]]; then
            local sentence="${BASH_REMATCH[1]}"
            BUFFER="${BASH_REMATCH[2]}"
            speak_and_clear "$sentence"
        else
            break
        fi
    done
}

# 模拟的 LLM 输出（token 序列）
TOKENS=(
    "计算机" "历史上" "有哪些" "经典的" " bug" "？\n"
    "第一个" "是" " Therac-25" "，" "放射" "治疗机" "的" "软件" "错误" "，"
    "导致" "至少" " 5" " 名" "患者" "死亡" "。\n"
    "第二个" "是" "阿丽亚娜" " 5" " 号" "火箭" "，"
    " 64" " 位" "浮点数" "转" " 16" " 位" "整数" "溢出" "，"
    "发射" " 37" " 秒" "后" "自毁" "。\n"
    "这些" "都是" "软件" "工程" "史上" "的" "重要" "教训" "。"
)

echo "=== 流式 token 输入，实时分句朗读 ==="
for token in "${TOKENS[@]}"; do
    # 还原转义
    token="$(echo -e "$token")"
    echo -n "[token] $token"
    BUFFER+="$token"
    flush_sentences
done

# 朗读剩余缓冲
if [[ -n "$BUFFER" && -n "$(echo "$BUFFER" | tr -d '[:space:]')" ]]; then
    echo ""
    echo "[flush 剩余] $BUFFER"
    speak_and_clear "$BUFFER"
fi

echo ""
echo "完成。"
