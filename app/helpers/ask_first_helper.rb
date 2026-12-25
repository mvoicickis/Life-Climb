# frozen_string_literal: true

# Words and picture for our own question window (lib/ask_first.js). Use it as the data of a form.
# No numbers in the words: the page can be older than what the climber just added.
module AskFirstHelper
  def ask_first_delete_camp(project)
    {
      turbo_confirm: t("ask_first.delete", title: project.title),
      ask_text: "#{t('ask_first.battles_stay')}\n#{t('ask_first.wins_stay')}",
      ask_warning: (t("ask_first.no_undo") if project.quantified?), # the only camp without Undo
      ask_keep: t("ask_first.keep"),
      ask_yes: t("ask_first.answer_delete"),
      ask_look: "tent",
      ask_picture: mountain_trail_tent_image_path(project),
      ask_light: image_path("camp_tent_light.webp"),
      ask_camp: project.id
    }.compact
  end

  def ask_first_finish_camp(project)
    {
      turbo_confirm: t("ask_first.finish", title: project.title),
      ask_text: t("ask_first.flag_goes_up"),
      ask_keep: t("ask_first.not_yet"),
      ask_yes: t("ask_first.answer_finish"),
      ask_good: true,
      ask_look: "tent",
      ask_picture: mountain_trail_tent_image_path(project),
      ask_light: image_path("camp_tent_light.webp"),
      ask_camp: project.id
    }
  end

  def ask_first_delete_battle(battle)
    {
      turbo_confirm: t("ask_first.delete_battle"),
      ask_text: t("ask_first.undo_after"),
      ask_keep: t("ask_first.keep"),
      ask_yes: t("ask_first.answer_delete"),
      ask_battle: battle.title
    }
  end

  def ask_first_delete_goal(goal)
    {
      turbo_confirm: t("ask_first.delete", title: goal.title),
      ask_text: "#{t('ask_first.camps_go')}\n#{t('ask_first.wins_stay')}",
      ask_warning: t("ask_first.no_undo"),
      ask_keep: t("ask_first.keep"),
      ask_yes: t("ask_first.answer_delete_goal"),
      ask_look: "mountain",
      ask_picture: image_path(MountainTrailHelper::MAP_DAY_PHOTO),
      ask_picture_night: image_path(MountainTrailHelper::MAP_NIGHT_PHOTO)
    }
  end
end
