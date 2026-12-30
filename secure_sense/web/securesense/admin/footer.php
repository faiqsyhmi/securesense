<?php
$current_year = date('Y');
$is_admin_page = true; // Since this is in admin folder
?>
<footer class="admin-footer">
    <div class="footer-links">
        <a href="../home.html" class="footer-link">
            <i class="fas fa-home"></i> Home
        </a>
        <span class="link-separator">•</span>
        <a href="../terms.html" class="footer-link">
            <i class="fas fa-file-contract"></i> Terms
        </a>
        <span class="link-separator">•</span>
        <a href="../privacy.html" class="footer-link">
            <i class="fas fa-shield-alt"></i> Privacy
        </a>
        <?php if(isset($_SESSION['admin_logged_in'])): ?>
            <span class="link-separator">•</span>
            <form action="logout.php" method="POST" style="display: inline;"><?= csrfField() ?>
                <button type="submit" class="footer-link" style="background: none; border: 0; cursor: pointer; font: inherit;">
                    <i class="fas fa-sign-out-alt"></i> Logout
                </button>
            </form>
        <?php endif; ?>
    </div>
    
    <div class="footer-copyright">
        &copy; <?= $current_year ?> SecureSense. All rights reserved.
        <span class="version-info">v1.0.0</span>
    </div>
</footer>

<style>
.admin-footer {
    margin-top: auto;
    padding: 1.5rem;
    background: #1f2330;
    border-top: 1px solid #2b2f3a;
    text-align: center;
    font-size: 0.9rem;
}

.footer-links {
    display: flex;
    justify-content: center;
    flex-wrap: wrap;
    gap: 0.5rem;
    margin-bottom: 0.75rem;
}

.footer-link {
    color: #00c9a7;
    text-decoration: none;
    display: inline-flex;
    align-items: center;
    gap: 0.3rem;
    transition: color 0.2s ease;
}

.footer-link:hover {
    color: #00a38a;
    text-decoration: none;
}

.link-separator {
    color: #2b2f3a;
    padding: 0 0.3rem;
}

.footer-copyright {
    color: #9fa8b8;
    margin-top: 0.5rem;
}

.version-info {
    color: #6c757d;
    margin-left: 0.5rem;
    padding-left: 0.5rem;
    border-left: 1px solid #2b2f3a;
}
</style>