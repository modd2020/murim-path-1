# แพลนสร้างรูปด้วย Gemini (เควสที่ 1: คืนเฝ้าโรงนา)

ภาพเหล่านี้เป็น concept และภาพทดสอบ ยังไม่ใช่สไปรต์จริงของเกม

## วิธีใช้

1. แนบภาพอ้างอิงตามตาราง แล้ววาง **สไตล์กลาง** ต่อด้วยพรอมป์ของงานนั้น
2. สั่งทีละงาน ถ้าหน้าหรือชุดเพี้ยน ให้แนบภาพอ้างอิงซ้ำแล้วสั่งแก้เฉพาะจุด
3. ดาวน์โหลดภาพขนาดเต็ม (ไม่ใช่ภาพแคปหน้าจอ) ตั้งชื่อตามตาราง แล้ววางลง Figma

| ลำดับ | งาน | ภาพที่แนบ | ชื่อไฟล์ |
|---|---|---|---|
| 1 | หมาป่าเทา 3 ท่า | `characters/mu_chen.png` (ดูลายเส้นเท่านั้น) | `wolf_grey.png` |
| 2 | จ่าฝูง 3 ท่า | ผลงานข้อ 1 | `wolf_leader.png` |
| 3 | มู่เฉินถืออาวุธ | `characters/mu_chen.png`, `characters/mu_chen_5dir.png` | `mu_chen_<อาวุธ>.png` |
| 4 | มู่เฉินเปลี่ยนชุด | ผลงานข้อ 3 | `mu_chen_<ชุด>.png` |
| 5 | ต้าหนิวท่าสู้ | `characters/da_niu.png` | `da_niu_fight.png` |
| 6 | โจรป่า (ใช้หลังออกจากหมู่บ้าน ไม่อยู่ในเควสที่ 1) | `characters/mu_chen.png` (ดูลายเส้นเท่านั้น) | `bandit.png` |

`battle/barn_night.jpg` คือภาพสนามที่วางรูปชุดแรกแล้ว

## สไตล์กลาง (วางนำหน้าทุกพรอมป์)

```
Korean murim action webtoon style, matching the attached reference art. Crisp confident dark ink outline, two-tone cel shading with hard-edged shadows, light from the upper left, muted earthy colors. Seen slightly from above, as in an isometric tactics game. Characters are 6 to 7 heads tall, never chibi. Background is one perfectly flat solid magenta #FF00FF. No ground, no cast shadow, no glow, no white halo around the outline, no text, no watermark. Every figure is complete, at the same scale, with wide empty gaps between figures, and touches neither another figure nor the image edge. Landscape image, highest resolution available.
```

## 1. หมาป่าเทา

```
Use the attached image only for the drawing style; do not draw the person.
Three separate drawings of the same lean, hungry grey mountain wolf, all facing the LOWER LEFT in three-quarter view. Realistic wolf anatomy: long legs, narrow chest, large paws, thick ragged winter neck fur, bushy tail. Dark charcoal back, mid-grey sides, pale cream belly and muzzle, amber eyes. Beautiful and dangerous, not cartoonish. Fur drawn as a few large pointed clumps, not many thin hairs.
Left to right: 1) standing alert, hackles raised, snarling; 2) prowling low, head down, teeth bared; 3) leaping to attack, front paws stretched forward, jaws open.
```

## 2. จ่าฝูง

```
Same style and same three poses as the attached grey wolf, facing the LOWER LEFT, but this is the pack leader: about 1.4 times bigger and heavier, black fur with a silver-grey mane, one old pale scar running across the left eye, a torn ear, amber eyes, a cold intelligent look.
Left to right: 1) standing tall, snarling; 2) prowling low; 3) leaping to attack.
```

## 3. มู่เฉินถืออาวุธ

สั่งทีละอาวุธ แทน `[WEAPON]` ด้วยบรรทัดด้านล่าง

```
The same young man as in the attached reference: same face, messy high ponytail, red headband, indigo cross-collar tunic with one grey patch on the front hem, tan sash, green broken half-disc jade pendant, white bandage wraps on forearms and shins, straw shoes. He carries no basket. He is holding [WEAPON]. Fingers clearly wrap around the grip and the whole weapon is visible.
Four separate drawings, left to right: 1) combat stance facing the LOWER RIGHT, knees bent; 2) wind-up of an attack toward the LOWER RIGHT; 3) the strike at full extension toward the LOWER RIGHT; 4) combat stance facing the UPPER RIGHT, seen from behind at three-quarter angle.
Same height, same weapon size and same outfit in all four. No motion lines, no effects.
```

- `wood_sword`: a plain wooden practice sword in the right hand
- `staff`: a plain wooden staff as tall as he is, held with both hands
- `sabre`: a single-edged curved Chinese sabre (dao) with a brass guard and dark red grip, in the right hand
- `sword`: a straight double-edged Chinese sword (jian) with a small jade-green guard, in the right hand
- `spear`: a long spear with a steel tip and a red horsehair tassel, held with both hands
- `bow`: a simple wooden recurve bow in the left hand, the right hand drawing an arrow

## 4. มู่เฉินเปลี่ยนชุด

```
Edit the attached image. Keep the face, hair, body, all four poses, the weapon and the hands exactly the same. Change only the clothes to: [OUTFIT]. Keep the jade pendant and the red headband. Keep the flat magenta #FF00FF background.
```

- `sect`: a clean off-white martial sect training robe with a dark red sash and dark blue-grey trousers
- `leather`: a dark green tunic under brown laced leather lamellar armor on the chest, one shoulder and the hips, worn and scratched, dark brown trousers

ผ้าฝ้ายปะชุนคือชุดในข้อ 3 อยู่แล้ว

## 5. ต้าหนิวท่าสู้

```
The same big young man as in the attached reference: same worried friendly face, grey headwrap, sleeveless brown tunic, reddish-brown leather apron, same heavy iron hammer.
Four separate drawings, left to right: 1) nervous combat stance facing the LOWER RIGHT, hammer held in both hands; 2) hammer raised overhead; 3) hammer smashing down toward the LOWER RIGHT; 4) combat stance facing the UPPER RIGHT, seen from behind at three-quarter angle.
```

## 6. โจรป่า

```
Use the attached image only for the drawing style, not for the person. A thin shabby mountain bandit, about 30, messy topknot, stubble, dirty dark grey cloth mask pulled down to the neck, ragged brown tunic, a strip of wolf fur on one shoulder, a chipped cheap sabre in the right hand.
Three separate drawings, left to right: 1) sneaking stance facing the LOWER LEFT; 2) slashing toward the LOWER LEFT; 3) flinching from a hit, still facing the LOWER LEFT.
```

# รอบที่ 2: ตอนเริ่มเกม (กระบองอย่างเดียว)

ข้อ 1-6 ด้านบนได้รูปครบแล้วใน `generated/` ตอนเริ่มเกมมู่เฉินมีแค่กระบอง (ไฟล์ `mu_chen_staff.png`) อาวุธอื่นเก็บไว้ใช้ภายหลัง

| ลำดับ | งาน | ภาพที่แนบ | ชื่อไฟล์ |
|---|---|---|---|
| 7 | มู่เฉิน: เดิน กัน โดนตี ล้ม (ได้แล้ว แต่ท่าเดิน 2 ท่าก้าวขาเดียวกัน) | `generated/mu_chen_staff.png` | `mu_chen_staff_react.png` |
| 8 | มู่เฉิน: ตีจากด้านหลัง และท่าซัดฝุ่น (ได้แล้ว) | `generated/mu_chen_staff.png` | `mu_chen_staff_back.png` |
| 9 | หมาป่าเทา: กัด โดนตี ล้ม (แล้วทำซ้ำกับจ่าฝูง) ได้แล้ว | `generated/wolf_grey.png`, `generated/wolf_leader.png` | `wolf_grey_react.png`, `wolf_leader_react.png` |
| 10 | ต้าหนิว: เดิน กัน โดนตี ล้ม (ได้แล้ว แต่ท่าเดิน 2 ท่าก้าวขาเดียวกัน) | `generated/da_niu_fight.png` | `da_niu_react.png` |
| 11 | เอฟเฟกต์รวม (ได้แล้ว) | `generated/mu_chen_staff.png` (ดูลายเส้น) | `fx_common.png` |

วางสไตล์กลางนำหน้าเหมือนเดิม ยกเว้นข้อ 11 ใช้พรอมป์ของตัวเองล้วน อาวุธและแขนขาต้องไม่ทับตัวข้างๆ (รอบแรกกระบี่ไม้ กระบอง และทวนทับกัน ต้องซ่อมขาเอง)

## 7. มู่เฉิน เดิน กัน โดนตี ล้ม

```
The same young man with the same plain wooden staff, same clothes, same size as in the attached image. No basket.
Five separate drawings, left to right, all facing the LOWER RIGHT: 1) walking, left foot forward, staff carried low in one hand; 2) walking, right foot forward, staff carried the same way; 3) blocking, staff held across the body with both hands; 4) flinching from a hit, body bent back, teeth clenched; 5) knocked down, lying on his side on the ground, staff beside him.
Very wide gaps: no staff, hand or foot may overlap the space of the next figure.
```

## 8. มู่เฉิน ตีจากด้านหลัง และท่าซัดฝุ่น

```
The same young man with the same plain wooden staff, same clothes, same size as in the attached image. No basket.
Four separate drawings, left to right: 1) seen from behind at three-quarter angle, facing the UPPER RIGHT, winding up a two-handed staff swing; 2) same back view, the staff strike at full extension toward the UPPER RIGHT; 3) facing the LOWER RIGHT, crouching to scoop up dirt with the left hand, staff in the right hand; 4) facing the LOWER RIGHT, left arm thrown forward with an open hand, having just thrown dirt, no dirt drawn.
Very wide gaps: no staff, hand or foot may overlap the space of the next figure.
```

## 9. หมาป่า กัด โดนตี ล้ม

```
The same wolf as in the attached image, same fur, same size, facing the LOWER LEFT.
Three separate drawings, left to right: 1) biting, head thrust forward, jaws snapping shut; 2) flinching from a hit, head turned away, one front paw lifted; 3) defeated, lying on its side, eyes closed, no blood.
```

## 10. ต้าหนิว เดิน กัน โดนตี ล้ม

```
The same big young man with the same iron hammer, same clothes, same size as in the attached image.
Five separate drawings, left to right, all facing the LOWER RIGHT: 1) walking, left foot forward, hammer carried low; 2) walking, right foot forward, hammer carried the same way; 3) blocking, hammer handle held across the chest with both hands; 4) flinching from a hit; 5) knocked down, sitting on the ground, dazed, hammer beside him.
Very wide gaps between figures.
```

## 11. เอฟเฟกต์รวม

```
2D game effect sheet in a Korean murim action webtoon style: solid flat cel-shaded shapes with crisp dark ink edges, no transparency, no soft glow, no blur. Background is one perfectly flat solid magenta #FF00FF. No characters, no weapons, no text.
Six separate effects in a grid of 3 columns by 2 rows, wide empty gaps, nothing touching: 1) a wide curved white-cream swing arc from a wooden staff; 2) a small sharp hit burst, cream with orange edges; 3) a big heavy hit burst with cracks and flying splinters, for a strong strike; 4) a thrown handful of dirt spreading in a cone toward the right, tan and brown; 5) a puff of dust on the ground; 6) three parallel curved claw slashes, dark red with pale edges.
```

# รอบที่ 3: ท่าเดินที่สลับขาจริง และหมาป่าท่าสวยขึ้น

ข้อ 7 ถึง 11 ได้ภาพครบแล้ว รอบนี้แก้ 2 เรื่อง คือท่าเดินที่ก้าวขาเดียวกันทุกภาพ และหมาป่าที่มีแต่มุมหน้า ทำตามลำดับนี้ ข้อ 12 และ 16 สำคัญที่สุด

| ลำดับ | งาน | ภาพที่แนบ | ชื่อไฟล์ |
|---|---|---|---|
| 12 | มู่เฉิน: ก้าวอีกขา 1 ภาพ | `generated/mu_chen_staff_react.png` | `mu_chen_walk_b.png` |
| 13 | มู่เฉิน: จังหวะขาสวนกัน 1 ภาพ | ผลงานข้อ 12 | `mu_chen_walk_mid.png` |
| 14 | ต้าหนิว: ก้าวอีกขา และจังหวะขาสวนกัน (สั่งทีละภาพ) | `generated/da_niu_react.png` | `da_niu_walk_b.png`, `da_niu_walk_mid.png` |
| 15 | มู่เฉินกับต้าหนิว: เดินหันหลัง คนละ 3 ภาพ (สั่งทีละภาพ) | `generated/mu_chen_staff_back.png`, `generated/da_niu_fight.png` | ดูตารางในข้อ 15 |
| 16 | หมาป่าเทา: วิ่ง 4 จังหวะ | `generated/wolf_grey.png` | `wolf_grey_run.png` |
| 17 | หมาป่าเทา: มุมหลัง | `generated/wolf_grey.png` | `wolf_grey_back.png` |
| 18 | จ่าฝูง: ทำข้อ 16 และ 17 ซ้ำ | `generated/wolf_leader.png` และผลงานข้อ 16, 17 | `wolf_leader_run.png`, `wolf_leader_back.png` |

Gemini มักวาดขาเดิมซ้ำเมื่อสั่งหลายท่าในภาพเดียว ข้อ 12 ถึง 15 จึงสั่งทีละภาพ และบอกขาจากตำแหน่งในภาพแทนคำว่าซ้ายขวา

## 12. มู่เฉิน ก้าวอีกขา

```
Look at the FIRST figure on the left of the attached image. Draw only that same young man, once, same size, same clothes, same head, same staff in the same hand, still walking toward the LOWER RIGHT. Change only the legs and the free arm: the legs are SWAPPED.
In the attached image the leg on the right side of the picture is in front. In the new drawing, the leg on the LEFT side of the picture, under the hand that holds the staff, swings forward and is planted in front, heel down, overlapping the other leg. The leg on the right side of the picture is now BEHIND, knee bent, heel lifted, pushing off the toes. The free arm swings back.
One single figure in the center of the image.
```

## 13. มู่เฉิน จังหวะขาสวนกัน

```
The same young man as in the attached image, same size, clothes, head and staff, walking toward the LOWER RIGHT. Draw the moment between two steps: he stands on one straight leg directly under his body, and the other leg passes beside it, knee bent, foot lifted just above the ground. The two legs are close together, not spread. The body is slightly taller than in the attached image. One single figure in the center of the image.
```

## 14. ต้าหนิว

ใช้พรอมป์ข้อ 12 แล้วตามด้วยข้อ 13 เปลี่ยน `young man` เป็น `big young man` และ `staff` เป็น `iron hammer`

## 15. เดินหันหลัง

สั่งทีละภาพในแชตเดียวกัน แยกแชตของมู่เฉินกับต้าหนิว เริ่มด้วยพรอมป์ 15.1 หรือ 15.2 (มีสไตล์กลางรวมไว้แล้ว ไม่ต้องวางเพิ่ม) แล้วส่ง 15.3 และ 15.4 ต่อ

| ภาพ | พรอมป์ | มู่เฉิน | ต้าหนิว |
|---|---|---|---|
| ก้าวแรก | 15.1 / 15.2 | `mu_chen_walk_back_a.png` | `da_niu_walk_back_a.png` |
| ขาสวนกัน | 15.3 | `mu_chen_walk_back_mid.png` | `da_niu_walk_back_mid.png` |
| ก้าวอีกขา | 15.4 | `mu_chen_walk_back_b.png` | `da_niu_walk_back_b.png` |

### 15.1 มู่เฉิน ก้าวแรก (แนบ `generated/mu_chen_staff_back.png`)

```
Korean murim action webtoon style, matching the attached reference art. Crisp confident dark ink outline, two-tone cel shading with hard-edged shadows, light from the upper left, muted earthy colors. Seen slightly from above, as in an isometric tactics game. Characters are 6 to 7 heads tall, never chibi. Background is one perfectly flat solid magenta #FF00FF. No ground, no cast shadow, no glow, no white halo around the outline, no text, no watermark. Draw ONE single figure, complete, in the center of the image, not touching the image edge. Landscape image, highest resolution available.

Look at the two figures on the left of the attached image, seen from behind. Draw that same young man once: same body, same clothes, same colors, same wooden staff. He is seen from BEHIND at three-quarter angle, walking calmly away from the viewer toward the UPPER RIGHT. We see his back and the back of his head, the face is hidden. Upright relaxed walk, not a fighting stance. The wooden staff is carried low in the hand on the RIGHT side of the picture, and the whole wooden staff is visible.
Legs, a clear wide step: the leg on the LEFT side of the picture is stepping forward, so its foot is farther from the viewer and HIGHER in the picture, flat on the ground. The leg on the RIGHT side of the picture is behind, its foot is nearer to the viewer and LOWER in the picture, heel lifted, pushing off the toes, the sole of the shoe partly visible.
```

### 15.2 ต้าหนิว ก้าวแรก (แนบ `generated/da_niu_fight.png`)

```
Korean murim action webtoon style, matching the attached reference art. Crisp confident dark ink outline, two-tone cel shading with hard-edged shadows, light from the upper left, muted earthy colors. Seen slightly from above, as in an isometric tactics game. Characters are 6 to 7 heads tall, never chibi. Background is one perfectly flat solid magenta #FF00FF. No ground, no cast shadow, no glow, no white halo around the outline, no text, no watermark. Draw ONE single figure, complete, in the center of the image, not touching the image edge. Landscape image, highest resolution available.

Look at the last figure on the right of the attached image, seen from behind. Draw that same big young man once: same body, same clothes, same colors, same iron hammer. He is seen from BEHIND at three-quarter angle, walking calmly away from the viewer toward the UPPER RIGHT. We see his back and the back of his head, the face is hidden. Upright relaxed walk, not a fighting stance. The iron hammer is carried low in the hand on the RIGHT side of the picture, and the whole iron hammer is visible.
Legs, a clear wide step: the leg on the LEFT side of the picture is stepping forward, so its foot is farther from the viewer and HIGHER in the picture, flat on the ground. The leg on the RIGHT side of the picture is behind, its foot is nearer to the viewer and LOWER in the picture, heel lifted, pushing off the toes, the sole of the shoe partly visible.
```

### 15.3 ขาสวนกัน (ใช้ได้ทั้งสองคน)

```
Edit the image you just made. Keep the head, back, clothes, colors, weapon, size and position exactly the same. Change only the legs: the moment between two steps. He stands on the leg on the LEFT side of the picture, straight, directly under his body. The leg on the RIGHT side of the picture passes beside it, knee bent, foot lifted just above the ground. The two legs are close together, not spread. One single figure, flat solid magenta #FF00FF background.
```

### 15.4 ก้าวอีกขา (ใช้ได้ทั้งสองคน)

```
Edit the image you just made. Keep the head, back, clothes, colors, weapon, size and position exactly the same. Change only the legs and the free arm: a clear wide step with the legs SWAPPED compared with the first image. Now the leg on the RIGHT side of the picture is stepping forward, its foot is farther from the viewer and HIGHER in the picture, flat on the ground. The leg on the LEFT side of the picture is behind, its foot is nearer to the viewer and LOWER in the picture, heel lifted, pushing off the toes. The free arm swings to the opposite side. One single figure, flat solid magenta #FF00FF background.
```

## 16. หมาป่าเทา วิ่ง 4 จังหวะ

```
The same grey wolf as in the attached image, same fur and same size, running toward the LOWER LEFT. Three-quarter view. Realistic wolf anatomy, lean and dangerous, strong shoulders, long legs, one clear flowing line from nose to tail. Head level with the shoulders and aimed straight ahead at the prey. Fur drawn as a few large pointed clumps. No blood.
Four separate drawings of one gallop, left to right: 1) gathered: all four legs tucked under the belly, back arched; 2) push-off: hind legs stretched back on the ground, front legs reaching forward; 3) flying: all four paws off the ground, body fully stretched; 4) landing: front paws on the ground, hind legs swinging forward.
Mouth closed or slightly open while running. Four clearly different leg positions. Very wide gaps between figures.
```

## 17. หมาป่าเทา มุมหลัง

```
The same grey wolf as in the attached image, same fur and same size, now seen from BEHIND at three-quarter angle, facing the UPPER RIGHT, away from the viewer. The rump and tail are nearest to the viewer, the head is farthest, and only the side of the muzzle is visible. Three-quarter view. Realistic wolf anatomy, lean and dangerous, strong shoulders, long legs, one clear flowing line from nose to tail. Head level with the shoulders and aimed straight ahead at the prey. Fur drawn as a few large pointed clumps. No blood.
Four separate drawings, left to right: 1) standing ready, weight low, hackles raised; 2) running, body stretched; 3) leaping to attack, front paws reaching away from the viewer; 4) flinching from a hit, body twisted.
Very wide gaps between figures.
```

## 18. จ่าฝูง

ใช้พรอมป์ข้อ 16 และ 17 เปลี่ยนประโยคแรกเป็น `The same black pack leader as in the first attached image, same scar and torn ear, in exactly the same poses as the second attached image.` แนบภาพจ่าฝูงเป็นภาพแรก และภาพหมาป่าเทาเป็นภาพที่สอง

## เช็กก่อนใส่ Figma

- พื้นหลังเป็นชมพู #FF00FF ล้วน ไม่มีเงาหรือขอบขาวรอบตัว
- นิ้วและด้ามอาวุธไม่ขาด ไม่มีมือเกิน
- จี้หยกเป็นครึ่งวงกลมขอบแตก ไม่ใช่วงแหวน
- ทุกท่าในภาพเดียวกันสูงเท่ากัน และไม่มีส่วนไหนโดนขอบภาพตัด
- ท่าเดิน: วางภาพก้าวแรกกับก้าวที่สองคู่กัน ขาที่อยู่หน้าต้องเป็นคนละข้าง ถ้าเหมือนกันให้สั่งใหม่
