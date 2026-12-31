# Agrega la extensión de widgets (MatixWidgets) a Runner.xcodeproj.
#
# La extensión vive FUERA del proyecto a propósito: mientras no exista su
# bundle id ni el App Group en el portal de Apple, meterla en el pbxproj
# rompería la firma de TestFlight. Este script la agrega cuando toca:
#
#   ruby MatixWidgets/agregar_extension.rb            # solo el target (CI)
#   ruby MatixWidgets/agregar_extension.rb --activar  # + App Group y esquema
#                                                     #   matixwidget en Runner
#
# Se corre desde app/ios, después de `flutter pub get` (usa
# Flutter/Generated.xcconfig para la versión). Es idempotente. Necesita la
# gema xcodeproj (viene con CocoaPods). Pasos completos en docs/Widgets.md §3.

require 'xcodeproj'

NOMBRE = 'MatixWidgets'
BUNDLE = 'dev.matix.matix.MatixWidgets'
GRUPO_APP = 'group.dev.matix.matix'
ESQUEMA = 'matixwidget'

activar = ARGV.include?('--activar')
dir = File.expand_path('..', __dir__)
proyecto = Xcodeproj::Project.open(File.join(dir, 'Runner.xcodeproj'))
app = proyecto.targets.find { |t| t.name == 'Runner' } or abort('No encuentro el target Runner')

if proyecto.targets.any? { |t| t.name == NOMBRE }
  puts "#{NOMBRE} ya estaba en el proyecto."
else
  ext = proyecto.new_target(:app_extension, NOMBRE, :ios, '17.0', nil, :swift)

  grupo = proyecto.main_group.find_subpath(NOMBRE, true)
  grupo.set_source_tree('<group>')
  grupo.set_path(NOMBRE)
  # SuenoExtras (bloqueo, Centro de control, actividad en vivo) y
  # SuenoActividad (compartido con Runner, que ya lo tiene en su pbxproj).
  ext.add_file_references([grupo.new_reference('MatixWidgets.swift'),
                           grupo.new_reference('SuenoExtras.swift'),
                           grupo.new_reference('SuenoActividad.swift'),
                           # Hoy, Siguiente, Calendario y Deshacer (WIDGETS).
                           grupo.new_reference('MatixWidgetsDinamicos.swift'),
                           # Meta, Entreno, Pregúntale y datos inventados.
                           grupo.new_reference('MatixWidgetsMas.swift')])
  grupo.new_reference('Info.plist')
  grupo.new_reference('MatixWidgets.entitlements')
  # Las poses de Matix (PNG chicos sacados de assets/mascota/).
  ext.resources_build_phase.add_file_reference(grupo.new_reference('Assets.xcassets'))

  # Debug, Release y Profile, como Runner.
  app.build_configurations.each do |c|
    next if ext.build_configurations.any? { |e| e.name == c.name }
    ext.add_build_configuration(c.name, c.name == 'Debug' ? :debug : :release)
  end

  generado = proyecto.files.find { |f| f.path.to_s.end_with?('Generated.xcconfig') }
  ext.build_configurations.each do |c|
    de_app = app.build_configurations.find { |a| a.name == c.name }&.build_settings || {}
    c.base_configuration_reference = generado if generado
    s = c.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = BUNDLE
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['INFOPLIST_FILE'] = "#{NOMBRE}/Info.plist"
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['CODE_SIGN_ENTITLEMENTS'] = "#{NOMBRE}/MatixWidgets.entitlements"
    s['CODE_SIGN_STYLE'] = de_app['CODE_SIGN_STYLE'] || 'Automatic'
    s['DEVELOPMENT_TEAM'] = de_app['DEVELOPMENT_TEAM'] if de_app['DEVELOPMENT_TEAM']
    s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
    s['SWIFT_VERSION'] = '5.0'
    s['TARGETED_DEVICE_FAMILY'] = '1,2'
    s['SKIP_INSTALL'] = 'YES'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks',
                                    '@executable_path/../../Frameworks']
    s['ENABLE_BITCODE'] = 'NO'
    # SuenoActividad.swift se compila en los dos targets: en la extensión el
    # intent escribe en la cola del App Group (encolarAccion).
    s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = '$(inherited) MATIX_EXTENSION'
  end

  # La app la incrusta (PlugIns/). Va ANTES de "Thin Binary": después, Xcode
  # ve un ciclo entre el script de Flutter y la copia de la extensión.
  copiar = app.new_copy_files_build_phase('Embed Foundation Extensions')
  copiar.symbol_dst_subfolder_spec = :plug_ins
  archivo = copiar.add_file_reference(ext.product_reference, true)
  archivo.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  fases = app.build_phases
  fases.delete(copiar)
  thin = fases.index { |f| f.respond_to?(:name) && f.name == 'Thin Binary' } || fases.length
  fases.insert(thin, copiar)
  app.add_dependency(ext)
  puts "#{NOMBRE} agregado al proyecto."
end

proyecto.save

if activar
  # App Group en Runner (la app escribe la foto ahí con home_widget).
  ent = File.join(dir, 'Runner', 'Runner.entitlements')
  texto = File.read(ent)
  unless texto.include?(GRUPO_APP)
    texto.sub!(%r{</dict>\s*</plist>\s*\z},
               "\t<key>com.apple.security.application-groups</key>\n" \
               "\t<array>\n\t\t<string>#{GRUPO_APP}</string>\n\t</array>\n" \
               "</dict>\n</plist>\n") or abort('No pude editar Runner.entitlements')
    File.write(ent, texto)
    puts 'App Group agregado a Runner.entitlements.'
  end

  # Esquema matixwidget:// para los toques de los widgets.
  info = File.join(dir, 'Runner', 'Info.plist')
  texto = File.read(info)
  unless texto.include?("<string>#{ESQUEMA}</string>")
    texto.sub!(%r{(<key>CFBundleURLTypes</key>\s*<array>)},
               "\\1\n\t\t<dict>\n\t\t\t<key>CFBundleURLName</key>\n" \
               "\t\t\t<string>dev.matix.matix.widgets</string>\n" \
               "\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n" \
               "\t\t\t\t<string>#{ESQUEMA}</string>\n\t\t\t</array>\n\t\t</dict>") \
      or abort('No pude editar Info.plist')
    File.write(info, texto)
    puts "Esquema #{ESQUEMA}:// agregado a Info.plist."
  end

  # Actividad en vivo de Sueño ("Durmiendo"): la app la puede iniciar.
  texto = File.read(info)
  unless texto.include?('NSSupportsLiveActivities')
    texto.sub!(%r{</dict>\s*</plist>\s*\z},
               "\t<key>NSSupportsLiveActivities</key>\n\t<true/>\n</dict>\n</plist>\n") \
      or abort('No pude editar Info.plist (NSSupportsLiveActivities)')
    File.write(info, texto)
    puts 'NSSupportsLiveActivities agregado a Info.plist.'
  end
end
