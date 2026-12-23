import { createRoot } from 'react-dom/client';
import { App } from '@/app/App';
import { inGame } from '@/services/transport';
import '@/styles/neenos.css';
import '@/styles/global.css';

if (!inGame) document.body.style.background = '#07090d';

createRoot(document.getElementById('root')!).render(<App />);
