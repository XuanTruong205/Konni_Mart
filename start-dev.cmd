@echo off
title Konni Mart Dev Launcher
echo Dang khoi dong he thong Konni Mart ket noi Supabase...
start "Konni Mart API (4000)" /D "D:\MyProjects\Konni_Mart_Admin" cmd /k "npm run dev:api"
start "Konni Mart Mini App (5173)" /D "D:\MyProjects\Konni_Mart" cmd /k "npm run dev"
start "Konni Mart Admin (5174)" /D "D:\MyProjects\Konni_Mart_Admin" cmd /k "npm run dev:web"
echo Da bat API (4000), Mini App (5173) va Admin (5174)!
