import { createPool } from './db.mjs';
import { createApp } from './app.mjs';

const port = Number(process.env.PORT || 4000);
const pool = createPool();
const app = createApp(pool);

app.listen(port, () => {
  console.log(`[Konni Mart API v1] Listening on http://localhost:${port}`);
});
