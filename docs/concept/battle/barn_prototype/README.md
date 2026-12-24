# หน้าทดลองสนามโรงนา (เควสที่ 1)

เปิด `index.html` ในเบราว์เซอร์ได้เลย ไม่ต้องติดตั้งอะไร ใช้ลองผังสนาม อาวุธ และชุด ไม่ใช่โค้ดของเกม (ของจริงคือ `BattleGrid.gd`) ค่าต่างๆ ในหน้านี้จึงเขียนไว้ในไฟล์ตรงๆ

- `build()` สร้างผังโซนโรงนาและสุ่มของวาง, `ground()` วาดพื้น, `draw()` วาดทุกเฟรม, `hero()` กับ `WP` คือแขนและอาวุธ
- เปลี่ยนรูปจริง: วางทับ `w_*.webp` (หมาป่า 570x375), `body_*.webp`, `near.webp`, `far.webp` ชื่อและขนาดเดิม

สร้างรูปชั่วคราวใหม่ (ต้องมี numpy, scipy, Pillow และ Playwright):

```
python3 tools/rig.py && python3 tools/wolf.py && node tools/wolf_export.js && python3 tools/pack.py
node tools/check.js
```

`check.js` ลองสุ่ม 300 ผัง (`bad 0` = เดินถึงกันครบ) และบันทึกภาพหน้าจอไว้ใน `tools/build/`
