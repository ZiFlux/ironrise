import { Controller, Get, UseGuards } from '@nestjs/common';
import { AuthGuard, UserId } from '../auth/auth.guard';
import { ArenaService } from './arena.service';

/** Арена: рейтинг бойца, соперники и топ. Бой — POST /v1/fights/arena/:id. */
@Controller('arena')
@UseGuards(AuthGuard)
export class ArenaController {
  constructor(private readonly arena: ArenaService) {}

  @Get()
  overview(@UserId() userId: string) {
    return this.arena.overview(userId);
  }

  @Get('top')
  top(@UserId() userId: string) {
    return this.arena.top(userId);
  }
}
