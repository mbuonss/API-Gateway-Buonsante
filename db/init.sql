CREATE TABLE IF NOT EXISTS sightings (
    id SERIAL PRIMARY KEY,
    object_code VARCHAR(50) NOT NULL,
    orbit_sector VARCHAR(50) NOT NULL,
    risk_level VARCHAR(20) NOT NULL,
    detected_by VARCHAR(100) NOT NULL,
    detected_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO sightings (object_code, orbit_sector, risk_level, detected_by)
VALUES
    ('COSMOS-2251-DEB', 'LEO-790km', 'HIGH', 'telescope-bootstrap'),
    ('STARLINK-3041', 'LEO-550km', 'LOW', 'telescope-bootstrap');