import Phaser from "phaser";

// Attrapez les étoiles : touchez l'écran (ou flèches) pour déplacer le joueur.
class Play extends Phaser.Scene {
  create() {
    const { width, height } = this.scale;
    this.player = this.add.rectangle(width / 2, height - 80, 70, 24, 0x3574f0);
    this.physics.add.existing(this.player);
    this.player.body.setCollideWorldBounds(true);
    this.stars = this.physics.add.group();
    this.score = 0;
    this.label = this.add.text(16, 16, "Score : 0", { fontSize: "28px", color: "#fff" });
    this.time.addEvent({ delay: 700, loop: true, callback: () => this.spawn() });
    this.physics.add.overlap(this.player, this.stars, (_, star) => {
      star.destroy();
      this.label.setText(`Score : ${++this.score}`);
    });
    this.keys = this.input.keyboard.createCursorKeys();
  }

  spawn() {
    const x = Phaser.Math.Between(20, this.scale.width - 20);
    const star = this.add.circle(x, -10, 12, 0xffd54f);
    this.stars.add(star);
    star.body.setVelocityY(Phaser.Math.Between(180, 320));
  }

  update() {
    const p = this.input.activePointer;
    const body = this.player.body;
    if (p.isDown) body.setVelocityX((p.x - this.player.x) * 6);
    else if (this.keys.left.isDown) body.setVelocityX(-420);
    else if (this.keys.right.isDown) body.setVelocityX(420);
    else body.setVelocityX(0);
    this.stars.getChildren().forEach((s) => s.y > this.scale.height + 20 && s.destroy());
  }
}

new Phaser.Game({
  type: Phaser.AUTO,
  backgroundColor: "#16181d",
  scale: { mode: Phaser.Scale.RESIZE, width: window.innerWidth, height: window.innerHeight },
  physics: { default: "arcade" },
  scene: Play,
});
