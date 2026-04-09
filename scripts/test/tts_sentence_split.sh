#!/bin/bash
# 分句队列测试：模拟流式输出，按句子逐一调用 say，观察衔接效果

RATE=200

speak_sentence() {
    local text="$1"
    echo "[说] $text"
    say -r $RATE "$text"
}

echo "=== 测试1：中文逐句，无停顿 ==="
speak_sentence "今天是个好日子。"
speak_sentence "阳光明媚，万里无云。"
speak_sentence "适合出去走走。"

echo ""
echo "=== 测试2：英文逐句 ==="
speak_sentence "The quick brown fox jumps over the lazy dog."
speak_sentence "It was a bright, sunny afternoon."
speak_sentence "Everything felt perfectly fine."

echo ""
echo "=== 测试3：中英混合逐句 ==="
speak_sentence "计算机历史上有很多经典 bug。"
speak_sentence "比如 Therac-25 放射治疗机的软件错误，导致多人死亡。"
speak_sentence "还有著名的千年虫问题，影响全球无数系统。"
speak_sentence "这些案例提醒我们软件质量的重要性。"

echo ""
echo "=== 测试4：短句密集（模拟快速流式输出） ==="
SENTENCES=(
    "好的。"
    "我来帮你查一下。"
    "稍等片刻。"
    "已经找到了。"
    "结果如下。"
)
for s in "${SENTENCES[@]}"; do
    speak_sentence "$s"
done

echo ""
echo "完成。"
