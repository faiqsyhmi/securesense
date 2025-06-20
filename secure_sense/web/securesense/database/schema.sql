-- Update your users table structure
ALTER TABLE users 
ADD COLUMN IF NOT EXISTS profile_image_url TEXT,
ADD COLUMN IF NOT EXISTS emergency_contacts JSON,
ADD COLUMN IF NOT EXISTS last_login_at DATETIME,
ADD COLUMN IF NOT EXISTS last_sync_at DATETIME;

-- Create sync logs table to track export operations
CREATE TABLE IF NOT EXISTS sync_logs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    sync_type VARCHAR(50) NOT NULL,
    total_records INT NOT NULL,
    synced_records INT NOT NULL,
    error_records INT NOT NULL,
    sync_timestamp DATETIME NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_sync_type (sync_type),
    INDEX idx_sync_timestamp (sync_timestamp)
);

-- Add indexes for better performance
ALTER TABLE users 
ADD INDEX IF NOT EXISTS idx_uid (uid),
ADD INDEX IF NOT EXISTS idx_email (email),
ADD INDEX IF NOT EXISTS idx_created_at (created_at),
ADD INDEX IF NOT EXISTS idx_last_sync_at (last_sync_at);