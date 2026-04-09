#!/bin/bash
# 基础测试：say 命令基本参数行为

RATE=200

echo "=== 1. 普通英文句子 ==="
say -r $RATE "Hello world. How are you today? I am fine, thank you!"

echo "=== 2. 中文句子 ==="
say -r $RATE "今天天气不错。你吃饭了吗？我还没有。"

echo "=== 3. 中英混合 ==="
say -r $RATE "今天是 Wednesday。明天有个 meeting，大概 3 点开始。"

echo "=== 4. 带换行（转成空格后）==="
TEXT="第一点是性能。\n第二点是稳定性。\n第三点是易用性。"
say -r $RATE "$(echo -e "$TEXT" | tr '\n' ' ')"

echo "=== 5. SSML 停顿标记 ==="
say -r $RATE "第一句。 [[slnc 400]] 第二句，稍有停顿。 [[slnc 400]] 第三句结束。"
