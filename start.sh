#!/bin/bash

set -e

DOMAIN="${domain_name}"

sudo yum update -y
sudo yum install -y gcc make curl bind-utils expect --allowerasing

if ! command -v noip2 &> /dev/null; then
    cd /tmp
    curl -LO https://www.noip.com/client/linux/noip-duc-linux.tar.gz
    tar xf noip-duc-linux.tar.gz
    cd noip-2.*
    make
    sudo cp noip2 /usr/local/bin/noip2
    sudo mkdir -p /usr/local/etc
fi

sudo /usr/local/bin/noip2 -K -c /usr/local/etc/no-ip2.conf 2>/dev/null || true
sudo rm -f /usr/local/etc/no-ip2.conf

cat > /tmp/noip2_config.exp <<'EOF'
#!/usr/bin/expect -f

set timeout 120

set email [lindex $argv 0]
set password [lindex $argv 1]

spawn /usr/local/bin/noip2 -C -c /usr/local/etc/no-ip2.conf

expect {
    -re "Please select.*" {
        exp_continue
    }

    -re "By typing the number associated with it.*" {
        send "0\r"
        exp_continue
    }

    -re "Please enter the login/email.*" {
        send "$email\r"
        exp_continue
    }

    -re "Please enter the password.*" {
        send "$password\r"
        exp_continue
    }

    -re "Please enter an update interval.*" {
        send "30\r"
        exp_continue
    }

    -re "Do you wish to run something at successful update.*" {
        send "n\r"
        exp_continue
    }

    -re "Only one host.*registered.*" {
        exp_continue
    }

    -re "Please select the host.*" {
        send "1\r"
        exp_continue
    }

    eof
}
EOF

chmod +x /tmp/noip2_config.exp

sudo /tmp/noip2_config.exp "${noip_email}" "${noip_password}" || true

if ! sudo test -f /usr/local/etc/no-ip2.conf; then
    echo "WARNING: no-ip2.conf not created, skipping noip2 setup"
else
    sudo chmod 600 /usr/local/etc/no-ip2.conf

    sudo tee /etc/systemd/system/noip2.service > /dev/null <<'EOF'
[Unit]
Description=No-IP Dynamic DNS Update Client
After=network-online.target
Wants=network-online.target

[Service]
Type=forking
ExecStart=/usr/local/bin/noip2 -c /usr/local/etc/no-ip2.conf
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

    sudo systemctl daemon-reload
    sudo systemctl enable noip2
    sudo systemctl restart noip2
fi

CURRENT_IP=$(curl -s http://checkip.amazonaws.com | tr -d '\n')

echo "Instance IP: $${CURRENT_IP} — waiting for $${DOMAIN} to resolve to it..."

for i in $(seq 1 30); do
    RESOLVED=$(dig +short "$${DOMAIN}" @8.8.8.8 \
        | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ { print; exit }' || true)

    echo "[$${i}/30] $${DOMAIN} -> $${RESOLVED:-<pending>}"

    if [ "$${RESOLVED}" = "$${CURRENT_IP}" ]; then
        echo "DNS propagated."
        break
    fi

    sleep 10
done

curl -sfL https://get.k3s.io | sh -

sudo k3s kubectl wait --for=condition=ready node --all --timeout=120s

mkdir -p /home/ec2-user/.kube
sudo cp /etc/rancher/k3s/k3s.yaml /home/ec2-user/.kube/config
sudo chown ec2-user:ec2-user /home/ec2-user/.kube/config

sudo k3s kubectl create secret generic hospital-secrets \
  --from-literal=connection-string="${connection_string}" \
  --dry-run=client -o yaml | sudo k3s kubectl apply -f -

cat > /home/ec2-user/deployment.yml <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: hospital-backend

spec:
  replicas: 2

  selector:
    matchLabels:
      app: hospital-backend

  template:
    metadata:
      labels:
        app: hospital-backend

    spec:
      containers:
      - name: hospital-backend
        image: kstkaan/hospital-backend:latest

        ports:
        - containerPort: 8080

        env:
        - name: ASPNETCORE_URLS
          value: "http://+:8080"

        - name: ConnectionStrings__DefaultConnection
          valueFrom:
            secretKeyRef:
              name: hospital-secrets
              key: connection-string

---

apiVersion: v1
kind: Service
metadata:
  name: hospital-backend-svc

spec:
  selector:
    app: hospital-backend

  ports:
  - port: 8080
    targetPort: 8080

  type: ClusterIP

---

apiVersion: apps/v1
kind: Deployment
metadata:
  name: hospital-frontend

spec:
  replicas: 2

  selector:
    matchLabels:
      app: hospital-frontend

  template:
    metadata:
      labels:
        app: hospital-frontend

    spec:
      containers:
      - name: hospital-frontend
        image: kstkaan/hospital-frontend:latest

        ports:
        - containerPort: 8080

---

apiVersion: v1
kind: Service
metadata:
  name: hospital-frontend-svc

spec:
  selector:
    app: hospital-frontend

  ports:
  - port: 80
    targetPort: 8080

  type: ClusterIP

EOF

cat > /home/ec2-user/ingress.yml <<EOF
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod

spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: ${certbot_email}

    privateKeySecretRef:
      name: letsencrypt-prod

    solvers:
    - http01:
        ingress:
          class: traefik

---

apiVersion: traefik.io/v1alpha1
kind: Middleware
metadata:
  name: hospital-api-prefix

spec:
  replacePathRegex:
    regex: ^/(Auth|Users|Department|Appointments|schedule|Schedule)(/.*)?$
    replacement: /api/\${1}\${2}

---

apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: hospital-legacy-api-ingress

  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
    traefik.ingress.kubernetes.io/router.middlewares: default-hospital-api-prefix@kubernetescrd

spec:
  ingressClassName: traefik

  tls:
  - hosts:
    - ${domain_name}
    secretName: hospital-tls

  rules:
  - host: ${domain_name}

    http:
      paths:
      - path: /Auth
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /Users
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /Department
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /Appointments
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /schedule
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /Schedule
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

---

apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: hospital-ingress

  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod

spec:
  ingressClassName: traefik

  tls:
  - hosts:
    - ${domain_name}
    secretName: hospital-tls

  rules:
  - host: ${domain_name}

    http:
      paths:
      - path: /api
        pathType: Prefix

        backend:
          service:
            name: hospital-backend-svc
            port:
              number: 8080

      - path: /
        pathType: Prefix

        backend:
          service:
            name: hospital-frontend-svc
            port:
              number: 80

EOF

sudo k3s kubectl apply -f https://github.com/cert-manager/cert-manager/releases/latest/download/cert-manager.yaml

sudo k3s kubectl wait \
  --for=condition=ready pod \
  -l app.kubernetes.io/instance=cert-manager \
  -n cert-manager \
  --timeout=180s

sudo k3s kubectl apply -f /home/ec2-user/deployment.yml

sudo k3s kubectl apply -f /home/ec2-user/ingress.yml
