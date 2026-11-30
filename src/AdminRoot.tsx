import Admin from './Admin';
import Brand from './Brand';

export default function AdminRoot() {
  return (
    <div className="admin-shell">
      <header className="admin-shell-header">
        <a className="brand" href="#/admin" aria-label="KONNI MART — Quản trị">
          <Brand />
        </a>
      </header>
      <main className="admin-workspace">
        <Admin adminOnly />
      </main>
    </div>
  );
}
