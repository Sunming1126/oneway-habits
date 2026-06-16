module.exports = {
  apps: [{
    name: 'chatbill-server',
    script: 'index.js',
    cwd: '/var/www/chatbill and reminder',
    env: {
      PORT: 8003,
      GOOGLE_APPLICATION_CREDENTIALS: '/var/www/chatbill and reminder/service-account.json',
      GOOGLE_PLAY_PACKAGE_NAME: 'com.chatbill.chatbill',
    },
    instances: 1,
    exec_mode: 'fork',
    autorestart: true,
    watch: false,
  }]
};
