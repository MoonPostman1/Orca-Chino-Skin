# 主题素材

开屏动画、桌宠与柔和水印通过 Core Animation 将夜景插画、眨眼图层、多彩发光线稿、飘雪、咖啡蒸汽及 Q 版桌宠逐层实时合成。

## 夜景原画（`chino-cafe.png`）

Use case: illustration-story. Asset type: a wide 16:9 wallpaper for Orca desktop and its animated launch scene. Draw recognizable Kafuu Chino (香風智乃) from Is the Order a Rabbit? (Gochuumon wa Usagi Desu ka?) in an original polished 2D anime cel-painted illustration, with precise cool blue long straight hair, blunt bangs, two black X hairpins, violet-blue eyes, classic Rabbit House blue waistcoat, white blouse and blue bow. She is calmly holding a white porcelain coffee cup near the right side, framed waist-up, face around 75% x and 39% y, by a softly lit café window with a snowy blue evening outside, amber lamp glow along the far right, and subtle steam. Keep the left 50% quiet blue-black dim café shadows for readable overlay typography, dark navy lower edge. Saturated but restrained ice-blue and amber highlights, gentle cinematic contrast, crisp anime lines and expressive face. Deliberate asymmetrical composition. No text, logos, watermarks, UI, or fake borders.

## 合眼帧（`chino-blink.png`）

Animation frame edit. Change only Chino's open eyes to softly closed anime eyelids for a natural blink. Keep the image framing, proportions, colors, pose, and all other details identical.

## Q 版智乃与提比桌宠（`chino-pet-open.png` / `chino-pet-blink.png`）

2D cel-shaded chibi Kafuu Chino in Rabbit House uniform seated cozily with fluffy white Angora rabbit Tippy perched on her head, holding a white porcelain coffee cup with blue rabbit emblem, paired with a pixel-aligned closed-eye blink/smile frame on a clean transparent alpha channel (`366 × 640`).

## 开屏线稿与声音

多彩发光线稿（`chino-outline.png`，冰蓝 → 紫罗兰 → 樱粉 → 香槟金渐变）由 `scripts/make-outline.swift` 从合眼帧提取生成，在开屏阶段配合动态扫光遮罩与外围流光弧线实时合成。

默认开屏台词与内置原声为「お店のお手伝い、ありがとうございます。」（谢谢你来店里帮忙。），叠加在 48 kHz 立体声玻璃风铃音轨（0.32、1.28、3.00 和 4.34 秒卡点）之上；`assets/voices/` 下另收录 25 条 48 kHz 原声切片供桌宠随机互动或开屏切换使用。音轨可通过 `scripts/make-intro-audio.sh` 重建或混入自有录音。

项目使用的角色形象来自《请问您今天要来点兔子吗？》。角色元素和原声片段的权利归各自权利人。应用包中的 MIT 许可证适用于本项目的原创程序代码。
