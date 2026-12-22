from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):

    dependencies = [
        ('api', '0001_initial'),
        ('maquinaria', '0017_turno_horometro'),
    ]

    operations = [
        migrations.AddField(
            model_name='synclog',
            name='registro_maquinaria',
            field=models.ForeignKey(
                blank=True, null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                related_name='sync_logs',
                to='maquinaria.registromaquinaria',
            ),
        ),
    ]
