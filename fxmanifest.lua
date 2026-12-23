fx_version 'cerulean'
game 'gta5'
name 'rsg-casino'
author 'RexShack'
version '1.23.4'
repository 'https://github.com/Rexshack-FiveM/rsg-casino'
description 'RSG Diamond Casino for FiveM for GTA V Enhanced: chip cage, slots, shared blackjack, roulette and three card poker tables'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/horses.lua' }
client_scripts { 'client/main.lua', 'client/slots.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua', 'server/slots.lua', 'server/tables.lua', 'server/wheel.lua', 'server/horses.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json', 'images/*.png' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
