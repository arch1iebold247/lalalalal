shared_script '@likizao_ac/client/library.lua'

fx_version "cerulean"
game "gta5"

author 'FUZZY@GSDEV'
description 'painel'
version '0.0.1'

lua54 'yes'

shared_script '@sx/linker.lua'
shared_script '@ox_lib/init.lua'

shared_scripts {
    'translations.lua',
    'shared_farm.lua',
}

client_scripts {
    'client/client.lua',
    'client/bank.lua'
}

server_scripts {
    "@oxmysql/lib/MySQL.lua",
    'server/prepare.lua',
    'server/server.lua',
    'server/bank.lua',
    'server/permission.lua',
    'server/farm.lua',
}



files {
	'web/index.html',
	'web/*',
	'web/**/*',
	'web/static/css/**/*',
	'web/static/js/**/*',
	'web/static/media/**/*',
	'web/assets/*'
}

ui_page 'web/index.html'

dependencies {
    'ox_lib',
    'oxmysql',
    'qbx_core'
}
