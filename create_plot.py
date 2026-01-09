import matplotlib
# GUIバックエンドがない環境で実行するため、'Agg'バックエンドを指定します
matplotlib.use('Agg')

import matplotlib.pyplot as plt
import numpy as np

# データの生成
x = np.linspace(0, 2 * np.pi, 400)
y = np.sin(x)

# グラフの作成
fig, ax = plt.subplots()
ax.plot(x, y)
ax.set_title('Sine Wave')
ax.set_xlabel('X-axis')
ax.set_ylabel('Y-axis')
ax.grid(True)

# ファイルに保存
plt.savefig('plot.png')

print("Graph has been saved to plot.png")
