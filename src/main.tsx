import React from 'react';
import { createRoot } from 'react-dom/client';
import App from '@app-root';
import './styles.css';
import './theme.css';

class ErrorBoundary extends React.Component<{ children: React.ReactNode }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError() { return { failed: true }; }
  render() { return this.state.failed ? <main className="empty"><h1>Ứng dụng cần tải lại</h1><p>Dữ liệu trên máy có thể đã cũ. Vui lòng tải lại để tiếp tục.</p><button onClick={() => location.reload()}>Tải lại</button></main> : this.props.children; }
}
createRoot(document.getElementById('app')!).render(<React.StrictMode><ErrorBoundary><App/></ErrorBoundary></React.StrictMode>);
