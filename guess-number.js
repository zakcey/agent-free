#!/usr/bin/env node
// 猜数字小游戏 - 控制台版
// 电脑随机生成 1-100 的数字，玩家输入猜测，提示大了或小了，猜中后显示尝试次数

const readline = require('readline');

const target = Math.floor(Math.random() * 100) + 1;
let attempts = 0;

const rl = readline.createInterface({
  input: process.stdin,
  output: process.stdout
});

console.log('='.repeat(40));
console.log('  猜数字游戏');
console.log('  我已经想好了一个 1-100 之间的数字');
console.log('='.repeat(40));

function ask() {
  rl.question(`\n第 ${attempts + 1} 次猜测，请输入你的数字: `, (input) => {
    const guess = parseInt(input, 10);
    if (isNaN(guess) || guess < 1 || guess > 100) {
      console.log('  请输入 1-100 之间的有效数字！');
      return ask();
    }
    attempts++;
    if (guess > target) {
      console.log('  ↓ 大了！再试试小一点的。');
      ask();
    } else if (guess < target) {
      console.log('  ↑ 小了！再试试大一点的。');
      ask();
    } else {
      console.log(`\n🎉 恭喜！猜中了！`);
      console.log(`  数字就是 ${target}，你总共猜了 ${attempts} 次。`);
      if (attempts <= 5) console.log('  评价: 神猜！👑');
      else if (attempts <= 10) console.log('  评价: 不错！👍');
      else console.log('  评价: 再接再厉！💪');
      rl.close();
    }
  });
}

ask();
