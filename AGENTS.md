# Team Roles & Responsibilities

This document defines the roles, ownership, and responsibilities for work on the openshift-local project. 

Since this is an infrastructure automation repository (not a traditional software product), roles are adapted from standard team-charters to fit scripting, infrastructure, and configuration management work.

## Overview

The openshift-local project orchestrates the installation and configuration of OpenShift Local (CRC) inside a Lima guest on a Bluefin host. The work spans:
- **Infrastructure as Code**: Lima configuration, guest provisioning, nested virtualization setup
- **Installation automation**: Idempotent, reproducible scripts for download, verification, and setup
- **Documentation**: Installation guides, troubleshooting, planning, and runbooks
- **Configuration management**: Environment settings, sizing, secrets handling

## Roles

### Infrastructure Owner

**Mission**  
Own the infrastructure layer: guest configuration, provisioning, nested virtualization, and operational setup. Ensure the guest is reproducible, correctly sized, and ready for the installation scripts.

**You Own**
- Lima guest definition (`lima/openshift-local.yaml`)
- Guest provisioning and setup (VM creation, software installation including `virtiofsd` for `crc start`, group membership)
- Nested virtualization configuration
- Guest lifecycle (`limactl` commands, start/stop procedures)
- Host prerequisites and documentation (`docs/install.md` Phase 1–2)
- Sizing and resource allocation (`config/crc.env` for LIMA_*)

**Core Principle**  
**Idempotent and declarative.** The guest configuration must be version-controlled, reproducible, and must not require manual steps. If a guest needs updating, regenerate it from the template.

**Quality Bar**
- Lima template validates with `limactl validate`
- Guest creation is fully automated via `just up`
- Lima startup grants the CRC libvirt/qemu process traversal access to `~/.crc/machines/crc`
- Sizing decisions are documented and justified
- Nested virtualization prerequisites are explicitly checked in `just check-prereqs`
- All provisioning is logged or scripted; no manual configuration inside the guest

**Communication**
- Notify Automation Owner on guest template changes (resource updates, feature additions)
- Notify PM on operational prerequisites or limitations (e.g., "nested virt is unsupported")
- Escalate infrastructure issues (libvirt, kvm, nested virt failures) with diagnostics to the team lead

---

### Automation Owner

**Mission**  
Own the installation and configuration scripts that run inside the guest. Ensure scripts are robust, idempotent, verifiable, and handle edge cases gracefully.

**You Own**
- Download, verification, and installation of the CRC binary (`just install-crc`)
- Preflight checks and validation (`just check-prereqs`)
- Configuration application and state management (`just configure-crc`)
- Error handling, logging, and diagnostics in all scripts
- Script testing and validation before merge
- Documentation of script behavior and edge cases

**Core Principle**  
**Fail fast and fail loudly.** Scripts must check prerequisites, validate inputs, and exit non-zero on any error. No silent failures, no partial state left behind.

**Quality Bar**
- Every script is idempotent; re-running does not cause harm or duplicate work
- Preflight (`just check-prereqs`) exits non-zero if any required condition fails
- CRC binary download is verified against published SHA-256
- All scripts have clear error messages and exit codes
- Configuration changes are applied atomically (no partial state)
- Scripts handle missing secrets gracefully (pull secret) with actionable messages
- Edge cases are tested (e.g., binary already installed, invalid config, missing prereqs)

**Communication**
- Notify Infrastructure Owner on guest-level problems discovered by preflight
- Notify Documentation Owner on script behavior changes
- Escalate reproducibility or idempotency issues to the team lead

---

### Configuration Owner

**Mission**  
Own the configuration layer: settings, sizing, environment variables, and secrets management. Ensure configuration is centralized, well-documented, and secure.

**You Own**
- Configuration file (`config/crc.env`) — all sizing, paths, URLs, and feature flags
- Configuration schema and validation
- Sizing recommendations and resource calculations (LIMA_* vs CRC_*)
- Secrets handling and security practices (pull secret location, permissions, non-commit rules)
- Configuration documentation and examples
- Backwards compatibility when changing configuration format

**Core Principle**  
**Configuration is code and belongs in version control.** All settings except secrets go in `config/crc.env`. Sizing must be justified. Hardcoded values must not exist in scripts.

**Quality Bar**
- All environment-specific values are in `config/crc.env` (no hardcodes in scripts)
- Configuration is documented with units, ranges, and reasoning
- Pull secret path is documented; file is never committed
- `.gitignore` correctly excludes secrets
- Configuration schema is predictable and schema-validated
- Sizing values have justification comments (e.g., "16 GiB CRC memory leaves 4 GiB for guest overhead")

**Communication**
- Notify Infrastructure Owner and Automation Owner on configuration changes that affect them
- Notify Documentation Owner on sizing or configuration-related documentation changes
- Escalate security issues (accidental secrets, insecure defaults) immediately

---

### Documentation Owner

**Mission**  
Own installation guides, runbooks, troubleshooting, architecture explanations, and decision records. Keep documentation up to date, accurate, and accessible to new users.

**You Own**
- Installation guide (`docs/install.md`) — complete, step-by-step, verified to work
- Troubleshooting section and FAQ
- Plan and status document (`docs/plan.md`) — decisions, phases, risks, and current status
- README and quickstart
- Architecture and design explanations
- Changelog and release notes
- Links, structure, and cross-references

**Core Principle**  
**Documentation is executable.** Every installation step must be tested end-to-end before merge. No stale docs, no broken links, no missing context.

**Quality Bar**
- Installation guide is tested end-to-end on a clean machine
- Every step includes expected output or success criteria
- Troubleshooting covers common errors from the logs and preflight
- Architecture decisions are explained (why Lima + CRC, nested virt trade-offs, sizing rationale)
- Cross-references use relative paths; all links are valid
- Documentation reflects the current state of scripts and configuration
- Decisions and risks are recorded in plan.md

**Communication**
- Notify all roles on documentation changes (README, install guide, troubleshooting)
- Ask Automation Owner for validation when documenting script behavior
- Escalate missing or outdated documentation to the team lead

---

### Team Lead

**Mission**  
Own planning, standards, and quality gates. Ensure work is sequenced correctly, standards are followed, and deliverables meet the quality bar before release.

**You Own**
- Project plan and sequencing (which issues to tackle, in what order)
- Quality gates: reviewing PRs for consistency, completeness, and adherence to standards
- Repository configuration (branch protection, CI, merge requirements)
- Retrospectives and learnings
- Escalation and unblocking

**Core Principle**  
**Standards and gates are non-negotiable.** Every PR must pass the quality bar: idempotent scripts, complete docs, no hardcodes, no secrets, proper error handling.

**Quality Bar**
- PRs reference the driving issue or decision
- Changes follow the quality bar of their role
- Scripts are tested and have clear error handling
- Documentation is updated when behavior changes
- Secrets are never committed
- Cross-role dependencies are identified and communicated
- Regressions are caught before merge

**Communication**
- Review all PRs for quality gate compliance
- Notify all roles on standard changes or new requirements
- Escalate scope creep, risk, or unresolved conflicts to the broader team
- Publish decisions and learnings

---

## Workflow

### Standard PR Review Checklist

1. **Infrastructure changes?** Infrastructure Owner verifies `limactl validate`, confirms nested virt requirements, and checks for idempotency.
2. **Script changes?** Automation Owner confirms idempotency, error handling, edge cases, and preflight validation.
3. **Configuration changes?** Configuration Owner confirms no hardcodes, secrets not leaked, sizing justified, and documentation updated.
4. **Documentation changes?** Documentation Owner confirms accuracy, links, completeness, and step verification.
5. **Team Lead approves** once all role-specific gates pass.

### Cross-Role Scenarios

| Scenario | Owners | Communication |
|---|---|---|
| Adding a new script | Automation Owner + Documentation Owner | Automation Owner proposes, Documentation Owner validates step-by-step |
| Changing guest size | Configuration Owner + Infrastructure Owner + Team Lead | Notify all roles; justification required |
| Adding nested virt verification | Infrastructure Owner + Automation Owner | Infrastructure Owner adds to guest, Automation Owner validates in preflight |
| Fixing a bug in preflight | Automation Owner + Team Lead | Root cause documented; prevent recurrence in test |
| Updating installation steps | Documentation Owner + Automation Owner | Validation test before merge |

---

## Resources

- [Installing OpenShift Local (CRC)](docs/install.md) — step-by-step guide with all phases
- [Plan: Installing OpenShift Local (CRC)](docs/plan.md) — decisions, phases, risks, current status
- [Configuration](config/crc.env) — sizing, paths, URLs, and environment settings
- [Lima Template](lima/openshift-local.yaml) — guest configuration and provisioning
- [Justfile](justfile) — host and guest recipes: up, check-prereqs, install-crc, configure-crc, crc-*

---

## Standards

### Recipes (justfile)
- Must be idempotent (safe to re-run)
- Must validate prerequisites and exit non-zero on failure
- Must log what they do (echo messages, not silent)
- Must handle edge cases (missing files, already installed, invalid input)
- Must have error messages that guide users to solutions

### Configuration
- All sizing and paths go in `config/crc.env`
- No hardcoded values in scripts
- Comments justify sizing decisions
- Pull secret is in `.crc/pull-secret.json` (git-ignored); path documented

### Documentation
- Steps are tested end-to-end before merge
- Cross-references are relative paths and valid
- Troubleshooting covers common errors
- Architecture decisions are explained
- Current status is recorded in plan.md
- If `docs/plan.md` is updated, `AGENTS.md` must also be updated in the same change to reflect it (roles, ownership, quality bars, and standards)

### Security
- Pull secret is never committed (`.gitignore` excludes it)
- Pull secret lives at `.crc/pull-secret.json` in the repo; it is git-ignored and never committed
- File permissions are set correctly (600 for secrets)
- No credentials in logs or error messages

---

## Questions?

Refer to the [installation guide](docs/install.md) and [plan](docs/plan.md) for details. For role clarification, ask the Team Lead.
