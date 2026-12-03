import { ArenaController } from './arena/arena.controller';
import { ArenaService } from './arena/arena.service';
import { DevController, devToolsEnabled } from './dev/dev.controller';
import { Controller, Get, MiddlewareConsumer, Module, NestModule } from '@nestjs/common';
import { RateLimitMiddleware } from './common/rate-limit.middleware';
import { JwtModule } from '@nestjs/jwt';
import { AdminController } from './admin/admin.controller';
import { AuthController } from './auth/auth.controller';
import { AuthGuard } from './auth/auth.guard';
import { AuthService } from './auth/auth.service';
import { EconomyController } from './economy/economy.controller';
import { EconomyService } from './economy/economy.service';
import { HeroService } from './hero/hero.service';
import { JointController } from './joint/joint.controller';
import { JointService } from './joint/joint.service';
import { LegalController } from './legal/legal.controller';
import { LogRetention, LogsController } from './logs/logs.controller';
import { PrismaService } from './prisma.service';
import { NotificationsController } from './push/notifications.controller';
import { PushController } from './push/push.controller';
import { PushService } from './push/push.service';
import { SocialController } from './social/social.controller';
import { SocialService } from './social/social.service';
import { FightsController } from './fights/fights.controller';
import { FightsService } from './fights/fights.service';
import { NickModerator } from './admin/nick-moderator.service';
import { WellbeingController } from './wellbeing/wellbeing.controller';
import { TrainingStateController } from './training-state/training-state.controller';
import { WorkoutsController } from './workouts/workouts.controller';
import { WorkoutsService } from './workouts/workouts.service';
import { AntiCheatService } from './workouts/anti-cheat.service';

@Controller('health')
class HealthController {
  @Get()
  check() {
    return { status: 'ok' };
  }
}

const jwtSecret = () => {
  const secret = process.env.JWT_SECRET;
  if (!secret || secret.length < 32) throw new Error('JWT_SECRET must be set and at least 32 characters long');
  return secret;
};

@Module({
  imports: [
    JwtModule.registerAsync({
      useFactory: () => ({ secret: jwtSecret(), signOptions: { expiresIn: '15m' } }),
    }),
  ],
  controllers: [
    LogsController, LegalController, AdminController,
    HealthController, AuthController, WorkoutsController, EconomyController, SocialController, FightsController, WellbeingController, TrainingStateController, PushController, NotificationsController, JointController, ArenaController,
    // Только на сервере разработки: выдача монет и прочие инструменты.
    ...(devToolsEnabled ? [DevController] : []),
  ],
  providers: [PrismaService, AuthService, AuthGuard, HeroService, WorkoutsService, AntiCheatService, EconomyService, SocialService, FightsService, ArenaService, PushService, JointService, LogRetention, NickModerator],
})
export class AppModule implements NestModule {
  /** Ограничение частоты: перебор паролей и заваливание запросами (common/rate-limit.ts). */
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(RateLimitMiddleware).forRoutes('*path');
  }
}
