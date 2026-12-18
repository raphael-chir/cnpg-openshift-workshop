apiVersion: postgresql.k8s.enterprisedb.io/v1
kind: Cluster
metadata:
  name: pg-${USER_NAME}
  namespace: ${NAMESPACE}
spec:
  imageName: docker.enterprisedb.com/k8s/postgresql:17.7
  instances: 3

  enableSuperuserAccess: true
  primaryUpdateMethod: switchover

  storage:
    size: 1Gi
  walStorage:
    size: 1Gi

  postgresql:
    parameters:
      max_connections: "100"
      shared_buffers: 128MB
      log_checkpoints: "on"
      log_lock_waits: "on"
      log_min_duration_statement: "1000"
    synchronous:
      method: any
      number: 1
      dataDurability: preferred

  replicationSlots:
    highAvailability:
      enabled: true
    updateInterval: 30

  resources:
    requests:
      cpu: 250m
      memory: 512Mi
    limits:
      cpu: "1"
      memory: 1Gi

  backup:
    barmanObjectStore:
      destinationPath: "s3://${S3_BUCKET}/"
      endpointURL: "${S3_ENDPOINT}"
      s3Credentials:
        accessKeyId:
          name: s3-creds
          key: ACCESS_KEY_ID
        secretAccessKey:
          name: s3-creds
          key: ACCESS_SECRET_KEY
        region:
          name: s3-creds
          key: REGION
      data:
        immediateCheckpoint: true
    retentionPolicy: "1d"
