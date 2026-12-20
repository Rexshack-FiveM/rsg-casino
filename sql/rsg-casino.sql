CREATE TABLE IF NOT EXISTS rsg_casino_state (
    name VARCHAR(40) NOT NULL PRIMARY KEY,
    value BIGINT NOT NULL
);

CREATE TABLE IF NOT EXISTS rsg_casino_wheel (
    citizenid VARCHAR(50) NOT NULL PRIMARY KEY,
    last_spin BIGINT NOT NULL DEFAULT 0,
    spins INT NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS rsg_casino_wheel_cars (
    citizenid VARCHAR(50) NOT NULL,
    model VARCHAR(40) NOT NULL,
    won INT NOT NULL DEFAULT 0,
    PRIMARY KEY (citizenid, model)
);
