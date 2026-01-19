# Security Policy — SecureSense

Thank you for helping make SecureSense secure. This document describes how to report security vulnerabilities and how we handle reports.

Responsible disclosure
- Preferred: Use GitHub's "Security advisory" or "Report a vulnerability" flow so maintainers can receive the report privately.
- Alternatively, open a private issue (if available) or send a direct message to the repository maintainer.
- If you cannot use GitHub private reporting, you may create a regular issue but mark it clearly as "SECURITY" in the title — note that public issues may expose the vulnerability to others; avoid posting exploit details in public.

What to include in a report
- A clear summary of the vulnerability and its impact.
- Affected repository path(s) and approximate versions/commit SHAs.
- Detailed reproduction steps, including minimal proof-of-concept (PoC) if safe to share.
- Any logs, screenshots, or commands needed to reproduce.
- Your contact email and, if you prefer, a PGP key for encrypted communication.

Our process
1. Acknowledgement — We aim to acknowledge all incoming reports within 3 business days.
2. Triage — We will assess severity, determine impacted components, and propose remediation steps within 7 calendar days (may vary based on complexity).
3. Fix and verification — We will work on a fix and will coordinate with you for verification when appropriate.
4. Public disclosure — We will coordinate with the reporter on the timeline for public disclosure. We respect reasonable embargo requests.

Severity guidelines
- Critical: remote code execution, data breach, account takeover, or ability to bypass authentication or authorization.
- High: Lateral privilege escalation, sensitive data exposure that requires local access, major injection vulnerabilities.
- Medium: Less impact XSS, CSRF on non-sensitive actions, information leakage that is non-critical.
- Low: Minor issues, style problems, or low-impact misconfigurations.

Safe submission recommendations
- Do not publicly disclose a vulnerability until it’s fixed or coordinated with the maintainer.
- If sharing PoC, redact or limit sensitive data where possible.
- If sending by email, request a PGP key or use the GitHub advisory flow.

Contact
- Preferred: GitHub Security Advisory for this repository
- If you cannot use that, open a new issue titled `SECURITY: <short description>` and include the required details; the maintainers will convert to a private advisory where possible.
- Optionally include your email in the report for follow-up.

Credits and bounty
- We will credit researchers who report valid vulnerabilities (unless they request anonymity).
- The project does not currently run a formal bug bounty program. Any rewards are at the project maintainer's discretion.

Thank you for helping us keep SecureSense safe.
