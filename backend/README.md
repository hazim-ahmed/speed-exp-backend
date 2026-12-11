# Speed-Exp Backend

خادم إدارة يوميات القبض والصرف والعهدة النقدية والحسابات البنكية والشيكات وحسابات المقاولين وربحية المشاريع (مراكز التكلفة).

## التقنيات
- **Runtime:** Node.js LTS (>= 20.11 / 22 LTS)
- **Framework:** Express 5 + TypeScript
- **ORM & DB:** Sequelize 6 + PostgreSQL 16 + `umzug` migrations (`sequelize_meta`)
- **Decimal Math:** PostgreSQL `NUMERIC(14, 2)` + `decimal.js`
- **Validation & Docs:** Zod + OpenAPI 3.0 (`/api/v1/openapi.json` و`/api/v1/docs`)
- **Arabic PDF Printing:** HTML/CSS RTL + headless Chromium via `puppeteer-core`

## التشغيل المحلي عبر Docker Compose

1. انسخ ملف البيئة وعدّل القيم:
   ```bash
   cd backend
   cp .env.example .env
   ```
   اضبط كلمات المرور و`JWT_SECRET` و`ADMIN_PASSWORD` في `.env`.

2. شغّل قاعدة البيانات والخادم:
   ```bash
   docker compose up -d --build
   ```
   سيقوم الخادم تلقائيًا بتشغيل الـ migrations ثم بدء الاستماع على المنفذ `3000`.

3. أنشئ المستخدم المسؤول الأول (مرة واحدة):
   ```bash
   docker compose exec backend npm run seed:admin
   ```

4. افتح توثيق OpenAPI التفاعلي:
   - Swagger UI: `http://localhost:3000/api/v1/docs`
   - OpenAPI JSON: `http://localhost:3000/api/v1/openapi.json`
   - Health check: `http://localhost:3000/api/v1/health`

## التشغيل للتطوير والاختبار

1. تشغيل قاعدة PostgreSQL المخصصة للاختبار فقط (على المنفذ `5433`):
   ```bash
   docker compose --profile test up -d postgres_test
   ```

2. تثبيت الحزم وتشغيل الـ migrations والاختبارات:
   ```bash
   npm install
   npm run typecheck
   npm run migrate
   npm test
   ```

## أوامر الـ Migrations
- `npm run migrate`: تطبيق كل الـ migrations المعلقة وتسجيلها في `sequelize_meta`.
- `npm run migrate:status`: عرض حالة الـ migrations المنفذة والمعلقة.
- `npm run migrate:undo`: التراجع عن آخر migration عند الحاجة.
