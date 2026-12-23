---
name: add-yugioh-card
description: Hướng dẫn thêm lá bài mới (Fusion, Spell, hoặc Trap) vào game Chess × Yu-Gi-Oh trong d:\chess, cập nhật Deck mẫu và bổ sung Unit Test.
---

# Thêm Lá Bài Mới (Chess × Yu-Gi-Oh)

Khi người dùng yêu cầu thêm một lá bài mới vào dự án `d:\chess`, hãy làm theo đúng quy trình 4 bước sau:

1. **Định nghĩa lá bài trong `src/core/cards.js`**:
   - Chọn `type`: `'fusion'`, `'spell'`, hoặc `'trap'`.
   - Với `'fusion'` / `'spell'`: khai báo `picks`, `targetMode` (`'own' | 'enemy' | 'empty_home'`), `canPick(B, pk, i, side, graveyard)`, và `resolve(B, pk, side, graveyard)`. Đảm bảo không làm Vua phe mình bị chiếu (hàm `getValidCardPicks` đã tự kiểm tra `!inCheck`).
   - Với `'trap'`: khai báo `trigger` (`'on_enemy_capture' | 'on_enemy_enter_half' | 'on_enemy_spell'`) và `canTrigger(ctx)`, sau đó xử lý hiệu ứng trong `GameEngine.resolveTrapDecision()` ở `src/core/engine.js`.
   - Luật bất biến: không lá bài nào được làm mất Vua hoặc để bên vừa đi bị chiếu. Trap `on_enemy_capture` mới nào làm bàn cờ thay đổi khác Khiên Thánh thì phải cập nhật phần tính `result` trong `GameEngine.playMove()`.
   - Sau khi lá bài được dùng, đi tiếp qua `_continueAfterCard()` (xử lý trường hợp không còn nước đi); không gán `phase = 'BATTLE'` trực tiếp.

2. **Thêm icon/art trong `src/ui/pieces.js`**:
   - Thêm ký hiệu vào `CARD_ICONS` hoặc đường dẫn ảnh vào `art` của lá bài trong `assets/cards/`.

3. **Cập nhật AI & Starter Decks (nếu cần)**:
   - Nếu lá bài là Trap mới, cập nhật `shouldActivateTrap` trong `src/core/ai.js`.
   - Có thể đưa vào `STARTER_DECKS` trong `src/core/decks.js` (giữ đúng `DECK_SIZE = 20`, `MAX_COPIES = 3`).

4. **Viết Unit Test trong `tests/test.html`**:
   - Thêm ít nhất 1 `test(...)` kiểm tra điều kiện kích hoạt và hiệu ứng của lá bài mới, sau đó chạy server (`server.ps1`) và kiểm tra `http://localhost:8765/tests/test.html` đạt 100% pass.
