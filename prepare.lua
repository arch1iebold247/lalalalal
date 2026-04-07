local function dbExec(query, params)
    if MySQL and MySQL.query and MySQL.query.await then
        return MySQL.query.await(query, params or {})
    end

    local p = promise.new()
    MySQL.query(query, params or {}, function(result)
        p:resolve(result)
    end)
    return Citizen.Await(p)
end

local function ensureSchema()
    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_groups (
            id INT NOT NULL AUTO_INCREMENT,
            name VARCHAR(64) NOT NULL,
            city VARCHAR(64) NOT NULL DEFAULT '',
            banner TEXT NULL,
            color VARCHAR(32) NOT NULL DEFAULT '200, 25, 25',
            radio INT NOT NULL DEFAULT 0,
            announce TEXT NULL,
            max_amount INT NOT NULL DEFAULT 500,
            discord TEXT NULL,
            coords LONGTEXT NULL,
            farm_reward INT NOT NULL DEFAULT 2000,
            farm_daily INT NOT NULL DEFAULT 2000,
            farm_per_farm INT NOT NULL DEFAULT 2000,
            farm_price INT NOT NULL DEFAULT 2500,
            farm_goal INT NOT NULL DEFAULT 5000,
            farm_goal_payment INT NOT NULL DEFAULT 0,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY uniq_painel_groups_name (name)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_group_bank (
            group_id INT NOT NULL,
            amount BIGINT NOT NULL DEFAULT 0,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (group_id),
            CONSTRAINT fk_painel_group_bank_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_uniforms (
            group_id INT NOT NULL,
            role_id INT NOT NULL,
            gender VARCHAR(8) NOT NULL,
            customization LONGTEXT NOT NULL,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (group_id, role_id, gender),
            CONSTRAINT fk_painel_uniforms_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_bans (
            id INT NOT NULL AUTO_INCREMENT,
            group_id INT NOT NULL,
            passport INT NOT NULL,
            reason TEXT NULL,
            banned_by INT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY uniq_painel_bans_group_passport (group_id, passport),
            CONSTRAINT fk_painel_bans_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_member_roles (
            group_id INT NOT NULL,
            passport INT NOT NULL,
            role_id INT NOT NULL DEFAULT 0,
            team_id INT NOT NULL DEFAULT 0,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (group_id, passport),
            CONSTRAINT fk_painel_member_roles_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_farm_deliveries (
            id BIGINT NOT NULL AUTO_INCREMENT,
            group_id INT NOT NULL,
            passport INT NOT NULL,
            farm_type VARCHAR(32) NOT NULL,
            delivered INT NOT NULL DEFAULT 0,
            delivered_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            KEY idx_painel_farm_deliveries_group (group_id),
            KEY idx_painel_farm_deliveries_passport (passport),
            CONSTRAINT fk_painel_farm_deliveries_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])

    dbExec([[
        CREATE TABLE IF NOT EXISTS painel_farm_goal_rewards (
            group_id INT NOT NULL,
            passport INT NOT NULL,
            rewarded_on DATE NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (group_id, passport, rewarded_on),
            CONSTRAINT fk_painel_farm_goal_rewards_group_id FOREIGN KEY (group_id) REFERENCES painel_groups(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
end

AddEventHandler("onResourceStart", function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end

    CreateThread(function()
        ensureSchema()
    end)
end)

