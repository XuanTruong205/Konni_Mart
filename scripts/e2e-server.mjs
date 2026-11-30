import { createApp } from '../server/app.mjs';
import { openDatabase } from '../server/db.mjs';
import { setAdmin } from '../server/admin-auth.mjs';
// Isolated in-memory database: browser tests never change the development store.
const db = await openDatabase(':memory:');
await setAdmin(db,'admin@gmail.com','123456');
const server = createApp({ db, limits: false }).listen(3002, '127.0.0.1');
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(async () => { await db.close(); process.exit(0); }));
