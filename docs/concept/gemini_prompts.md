# แพลนสร้างรูปด้วย Gemini (เควสที่ 1: คืนเฝ้าโรงนา)

ภาพเหล่านี้เป็น concept และภาพทดสอบ ยังไม่ใช่สไปรต์จริงของเกม

## วิธีใช้

1. แนบภาพอ้างอิงตามตาราง แล้ววาง **สไตล์กลาง** ต่อด้วยพรอมป์ของงานนั้น
2. สั่งทีละงาน ถ้าหน้าหรือชุดเพี้ยน ให้แนบภาพอ้างอิงซ้ำแล้วสั่งแก้เฉพาะจุด
3. ดาวน์โหลดภาพขนาดเต็ม (ไม่ใช่ภาพแคปหน้าจอ) ตั้งชื่อตามตาราง แล้ววางลง Figma

| ลำดับ | งาน | ภาพที่แนบ | ชื่อไฟล์ |
|---|---|---|---|
| 1 | หมาป่าเทา 3 ท่า | `characters/mu_chen.png` (ดูลายเส้นเท่านั้น) | `wolf_grey.png` |
| 2 | จ่าฝูงแผลเป็น 3 ท่า | ผลงานข้อ 1 | `wolf_leader.png` |
| 3 | มู่เฉินถืออาวุธ | `characters/mu_chen.png`, `characters/mu_chen_5dir.png` | `mu_chen_<อาวุธ>.png` |
| 4 | มู่เฉินเปลี่ยนชุด | ผลงานข้อ 3 | `mu_chen_<ชุด>.png` |
| 5 | ต้าหนิวท่าสู้ | `characters/da_niu.png` | `da_niu_fight.png` |
| 6 | โจรป่า | `characters/mu_chen.png` (ดูลายเส้นเท่านั้น) | `bandit.png` |

`battle/barn_night.jpg` คือภาพสนามที่จะเอารูปไปวาง และ `battle/wolf_poses_placeholder.png` ใช้ดูท่า ทั้งสองภาพมีหมาป่าชั่วคราว อย่าแนบเป็นตัวอย่างสไตล์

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

## 2. จ่าฝูงแผลเป็น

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

## เช็กก่อนใส่ Figma

- พื้นหลังเป็นชมพู #FF00FF ล้วน ไม่มีเงาหรือขอบขาวรอบตัว
- นิ้วและด้ามอาวุธไม่ขาด ไม่มีมือเกิน
- จี้หยกเป็นครึ่งวงกลมขอบแตก ไม่ใช่วงแหวน
- ทุกท่าในภาพเดียวกันสูงเท่ากัน และไม่มีส่วนไหนโดนขอบภาพตัด
