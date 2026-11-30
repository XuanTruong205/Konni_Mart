import { openDatabase } from '../server/db.mjs';
import { setAdmin } from '../server/admin-auth.mjs';
import { z } from 'zod';
let input = '';
for await (const chunk of process.stdin) { input += chunk; if(input.length > 4096) throw new Error('Dữ liệu thiết lập quá lớn.'); }
const { email, password } = z.object({ email: z.email().max(254), password: z.string().min(6).max(256) }).strict().parse(JSON.parse(input));
const db = await openDatabase(process.env.DATABASE_URL || process.env.POSTGRES_URL || process.env.DATABASE_PATH);
try { await setAdmin(db, email, password); console.log(`Đã thiết lập quản trị viên ${email}. Mật khẩu đã được băm; các phiên cũ đã thu hồi.`); }
finally { await db.close(); }
