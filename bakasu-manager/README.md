# Our own BakaSU manager

The kernels from this branch obey one manager app only: BakaSU built by
[bakasu-manager.yml](../.github/workflows/bakasu-manager.yml) and signed with our own key. The official
BakaSU app, KernelSU's and anybody else's get no root on them.

- `certificate.txt`: the certificate of our key, the way the kernel compares it. `build_kernel.sh`
  builds it into KernelSU in place of the ones KernelSU ships, and stops if any other is left.
- `apk_cert.py`: prints the certificate the kernel sees in an APK.

## The key

It is ours alone: one file and its password, plus a copy of both as secrets of the GitHub environment
`bakasu-manager-signing`, which only a job we approve can read. Keep a backup of the file. Without the
key there are no more updates for the installed app, and a new key needs a new kernel as well.

    keytool -genkeypair -storetype PKCS12 -keystore ~/bakasu-manager.p12 -alias manager -keyalg RSA -keysize 2048 -sigalg SHA256withRSA -validity 10000 -dname "CN=app"
    keytool -exportcert -keystore ~/bakasu-manager.p12 -alias manager -file ~/bakasu-manager.der
    printf '0x%x:%s\n' $(stat -c %s ~/bakasu-manager.der) $(sha256sum ~/bakasu-manager.der | cut -d' ' -f1)

The last line goes into `certificate.txt`. RSA-2048 and the short name matter: the kernel takes
certificates of at most 1024 bytes.

The environment comes before the secrets and before the first run, because GitHub creates a missing
one without any protection. These two make us its only approver and let in only the branch `resukisu`:

    gh api -X PUT repos/allmycodeisfromllm/A137F-A/environments/bakasu-manager-signing -F "reviewers[][type]=User" -F "reviewers[][id]=$(gh api user --jq .id)" -F "deployment_branch_policy[protected_branches]=false" -F "deployment_branch_policy[custom_branch_policies]=true"
    gh api repos/allmycodeisfromllm/A137F-A/environments/bakasu-manager-signing/deployment-branch-policies -f name=resukisu

Then the secrets:

    base64 -w0 ~/bakasu-manager.p12 | gh secret set BAKASU_MANAGER_KEYSTORE --env bakasu-manager-signing -R allmycodeisfromllm/A137F-A
    gh secret set BAKASU_MANAGER_KEYSTORE_PASSWORD --env bakasu-manager-signing -R allmycodeisfromllm/A137F-A

Approve a signing request only if you started that run yourself.

## Updates

Actions, "Build BakaSU manager", "Run workflow", branch `resukisu`. The app is built from the KernelSU
commit the branch pins at that moment, the one its next kernel gets, and lands in the release
`bakasu-manager`, where the installed app's own update check finds it.

App and kernel have to speak the same UAPI version. When KernelSU raises it: flash the new kernel
first, restart, update the app, open it once and restart again. Modules stay off until then.
