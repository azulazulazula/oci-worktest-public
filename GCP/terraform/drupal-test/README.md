# GCP の Nginx 検証

VMを作成した後、GitHub Actionsの `GCP Nginx パッケージ準備` で取得した
`nginx-debian12-amd64` を展開します。プロジェクトを指定し、OS Loginで
管理者アクセスできるアカウントで、展開したフォルダから実行します。

```powershell
$gcpProject = 'GCPプロジェクトID'
$packages = (Get-ChildItem -File -Filter '*.deb').FullName
gcloud compute ssh drupal-test --project=$gcpProject --zone=us-west1-b --tunnel-through-iap --command='mkdir -p ~/nginx-debs'
gcloud compute scp $packages 'drupal-test:nginx-debs/' --project=$gcpProject --zone=us-west1-b --tunnel-through-iap
gcloud compute ssh drupal-test --project=$gcpProject --zone=us-west1-b --tunnel-through-iap --command='sudo dpkg --install --skip-same-version --refuse-downgrade ~/nginx-debs/*.deb && sudo nginx -t && sudo systemctl enable --now nginx'
```

Windowsのブラウザで確認するには、次のコマンドを実行したまま
`http://localhost:8080` を開きます。

```powershell
gcloud compute ssh drupal-test --project=$gcpProject --zone=us-west1-b --tunnel-through-iap --ssh-flag=-N --ssh-flag=-L --ssh-flag=127.0.0.1:8080:127.0.0.1:80
```
