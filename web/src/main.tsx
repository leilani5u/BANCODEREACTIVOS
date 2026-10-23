import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import App from './App'
import { ProveedorAuth } from './auth'
import ProveedorTema from './ProveedorTema'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <BrowserRouter>
      <ProveedorTema>
        <ProveedorAuth>
          <App />
        </ProveedorAuth>
      </ProveedorTema>
    </BrowserRouter>
  </StrictMode>,
)
