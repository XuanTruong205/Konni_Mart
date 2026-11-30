import { createApp } from '../server/app.mjs';
import { openDatabase } from '../server/db.mjs';
import { setAdmin } from '../server/admin-auth.mjs';
// Isolated in-memory database: browser tests never change the development store.
const db = openDatabase(':memory:');
await setAdmin(db,'admin@gmail.com','123456');
// Runtime capability for isolated integration tests; DB settings stay off until
// an individual test explicitly configures delivery through the Admin API.
const server = createApp({ db, careStage: 3, limits: false, deliveryEnabled: true }).listen(3002, '127.0.0.1');
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => { db.close(); process.exit(0); }));
