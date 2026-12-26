import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

const bg = Color(0xFF100B20), panel = Color(0xFF211536), pink = Color(0xFFFF65B8), purple = Color(0xFFB58AFF);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await FirebaseAuth.instance.signInAnonymously();
  runApp(const YangApp());
}
class YangApp extends StatelessWidget {
  const YangApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'Yang',
    theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: bg, colorScheme: ColorScheme.fromSeed(seedColor: pink, brightness: Brightness.dark)),
    home: const HomeScreen());
}
const games = ['Memory', 'XO', 'Hangman', 'Mastermind', 'Connect 4'];
Map<String,dynamic> initialState(String game) {
  final r=Random();
  if(game=='XO') return {'board':List.filled(9,''),'winner':''};
  if(game=='Connect 4') return {'board':List.filled(42,''),'winner':''};
  if(game=='Memory') { final c=<int>[0,1,2,3,4,5,0,1,2,3,4,5]..shuffle(r); return {'cards':c,'open':<int>[],'matched':<int>[],'winner':''}; }
  if(game=='Hangman') { const w=['PLANET','PURPLE','GARDEN','PUZZLE','FRIEND','GALAXY']; return {'word':w[r.nextInt(w.length)],'guesses':<String>[],'winner':''}; }
  return {'secret':List.generate(4,(_)=>r.nextInt(6)),'guesses':<String>[],'winner':''};
}
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  Future<void> create(BuildContext context,String game) async {
    try {
      final uid=FirebaseAuth.instance.currentUser!.uid;
      final code=List.generate(6,(_)=>'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[Random().nextInt(32)]).join();
      await FirebaseFirestore.instance.collection('rooms').doc(code).set({'game':game,'players':{uid:'Player 1'},'turn':uid,'state':initialState(game),'status':'waiting','createdAt':FieldValue.serverTimestamp()});
      if(context.mounted) Navigator.push(context,MaterialPageRoute(builder:(_)=>RoomScreen(code:code)));
    } catch(e) { if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString()))); }
  }
  Future<void> join(BuildContext context,String code) async {
    try {
      final ref=FirebaseFirestore.instance.collection('rooms').doc(code.trim().toUpperCase());
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final s=await tx.get(ref); if(!s.exists) throw Exception('Room not found');
        final d=s.data()!; final p=Map<String,dynamic>.from(d['players']); final uid=FirebaseAuth.instance.currentUser!.uid;
        if(!p.containsKey(uid)){if(p.length>=2) throw Exception('Room is full');p[uid]='Player 2';tx.update(ref,{'players':p,'status':'playing'});}
      });
      if(context.mounted) Navigator.push(context,MaterialPageRoute(builder:(_)=>RoomScreen(code:code.trim().toUpperCase())));
    } catch(e) { if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString()))); }
  }
  @override Widget build(BuildContext context) => Scaffold(body:SafeArea(child:ListView(padding:const EdgeInsets.all(22),children:[
    const SizedBox(height:24),const Center(child:Text('Yang 💞',style:TextStyle(fontSize:40,fontWeight:FontWeight.w900,color:pink))),
    const Center(child:Text('Play together, anywhere',style:TextStyle(color:Colors.white70))),const SizedBox(height:28),
    const Text('Choose a game',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    for(final g in games) Card(color:panel,child:ListTile(title:Text(g,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:const Text('Online • 2 players'),trailing:const Icon(Icons.chevron_right,color:pink),onTap:()=>create(context,g))),
    const SizedBox(height:12),OutlinedButton.icon(onPressed:(){
      final c=TextEditingController();
      showDialog(context:context,builder:(_)=>AlertDialog(backgroundColor:panel,title:const Text('Join room'),content:TextField(controller:c,maxLength:6,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(hintText:'ROOM CODE')),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){Navigator.pop(context);join(context,c.text);},child:const Text('Join'))]));
    },icon:const Icon(Icons.group_add),label:const Text('Join with room code'))
  ])));
}
class RoomScreen extends StatelessWidget {
  final String code; const RoomScreen({super.key,required this.code});
  @override Widget build(BuildContext context) {
    final ref=FirebaseFirestore.instance.collection('rooms').doc(code); final uid=FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(appBar:AppBar(title:Text('Room $code'),backgroundColor:bg),body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:ref.snapshots(),builder:(context,s){
      if(!s.hasData)return const Center(child:CircularProgressIndicator()); if(!s.data!.exists)return const Center(child:Text('Room closed'));
      final d=s.data!.data()!; final p=Map<String,dynamic>.from(d['players']); final st=Map<String,dynamic>.from(d['state']); final turn=d['turn'] as String;
      if(p.length<2)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('Waiting for player 2...'),const SizedBox(height:10),const Text('Share this code'),SelectableText(code,style:const TextStyle(fontSize:34,color:pink,fontWeight:FontWeight.bold))]));
      final other=p.keys.firstWhere((k)=>k!=uid);
      return Column(children:[Padding(padding:const EdgeInsets.all(12),child:Text(turn==uid?'Your turn':'Opponent turn',style:const TextStyle(color:pink,fontSize:18))),
        Expanded(child:GameBoard(game:d['game'],state:st,mark:p.keys.toList().indexOf(uid)==0?'X':'O',enabled:turn==uid&&(st['winner']??'')=='',onMove:(next)=>ref.update({'state':next,'turn':other}))),
        if((st['winner']??'')!='') Padding(padding:const EdgeInsets.all(14),child:Text('Round finished: '+st['winner'].toString(),style:const TextStyle(color:pink,fontSize:22)))
      ]);
    }));
  }
}
class GameBoard extends StatelessWidget {
  final String game; final Map<String,dynamic> state; final String mark; final bool enabled; final ValueChanged<Map<String,dynamic>> onMove;
  const GameBoard({super.key,required this.game,required this.state,required this.mark,required this.enabled,required this.onMove});
  @override Widget build(BuildContext context) {
    if(game=='XO') {final b=List<String>.from(state['board']);return GridView.builder(padding:const EdgeInsets.all(22),itemCount:9,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:8,mainAxisSpacing:8),itemBuilder:(_,i)=>InkWell(onTap:!enabled||b[i]!=''?null:(){b[i]=mark;onMove({...state,'board':b,'winner':xo(b)});},child:Container(decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(14)),child:Center(child:Text(b[i],style:const TextStyle(fontSize:48,color:pink))))));}
    if(game=='Connect 4') {final b=List<String>.from(state['board']);return GridView.builder(padding:const EdgeInsets.all(10),itemCount:42,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:7,crossAxisSpacing:4,mainAxisSpacing:4),itemBuilder:(_,i)=>InkWell(onTap:!enabled?null:(){final c=i%7;var r=-1;for(var y=5;y>=0;y--){if(b[y*7+c]==''){r=y;break;}}if(r<0)return;b[r*7+c]=mark;onMove({...state,'board':b,'winner':connect(b,r,c,mark)});},child:Container(decoration:const BoxDecoration(color:panel,shape:BoxShape.circle),child:Center(child:Text(b[i]==''?'':'●',style:const TextStyle(color:pink,fontSize:24))))));}
    if(game=='Memory') {final c=List<int>.from(state['cards']),o=List<int>.from(state['open']),m=List<int>.from(state['matched']);return GridView.builder(padding:const EdgeInsets.all(20),itemCount:c.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,crossAxisSpacing:8,mainAxisSpacing:8),itemBuilder:(_,i)=>InkWell(onTap:!enabled||m.contains(i)||o.contains(i)?null:(){final no=o.length>=2?<int>[i]:[...o,i];final nm=[...m];if(no.length==2&&c[no[0]]==c[no[1]])nm.addAll(no);onMove({...state,'open':no,'matched':nm,'winner':nm.length==c.length?'Completed':''});},child:Container(decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(12)),child:Center(child:Text(m.contains(i)||o.contains(i)?(c[i]+1).toString():'?',style:const TextStyle(fontSize:30,color:purple))))));}
    if(game=='Hangman') {final w=state['word'] as String,g=List<String>.from(state['guesses']);return ListView(padding:const EdgeInsets.all(18),children:[Text(w.split('').map((x)=>g.contains(x)?x:'_').join(' '),textAlign:TextAlign.center,style:const TextStyle(fontSize:28,letterSpacing:4)),const SizedBox(height:25),Wrap(spacing:6,runSpacing:6,children:'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('').map((x)=>SizedBox(width:42,child:FilledButton(onPressed:!enabled||g.contains(x)?null:(){final ng=[...g,x];onMove({...state,'guesses':ng,'winner':w.split('').every(ng.contains)?'Guessed':''});},child:Text(x)))).toList())]);}
    final guesses=List<String>.from(state['guesses']);final input=TextEditingController();
    return ListView(padding:const EdgeInsets.all(20),children:[const Text('Guess the 4-digit code using digits 0–5.'),TextField(controller:input,maxLength:4,keyboardType:TextInputType.number,decoration:const InputDecoration(hintText:'Example: 1250')),FilledButton(onPressed:!enabled?null:(){final v=input.text;if(!RegExp(r'^[0-5]{4}$').hasMatch(v))return;final sec=List<int>.from(state['secret']);final exact=List.generate(4,(i)=>sec[i]==int.parse(v[i])).where((x)=>x).length;onMove({...state,'guesses':[...guesses,'$v — $exact exact'],'winner':exact==4?'Cracked':''});},child:const Text('Submit')),for(final x in guesses.reversed)Text(x)]);
  }
  String xo(List<String>b){const l=[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];for(final x in l){if(b[x[0]]!=''&&b[x[0]]==b[x[1]]&&b[x[1]]==b[x[2]])return b[x[0]];}return '';}
  String connect(List<String>b,int r,int c,String mark){for(final d in [[0,1],[1,0],[1,1],[1,-1]]){var n=1;for(final s in [-1,1]){var y=r+d[0]*s,z=c+d[1]*s;while(y>=0&&y<6&&z>=0&&z<7&&b[y*7+z]==mark){n++;y+=d[0]*s;z+=d[1]*s;}}if(n>=4)return 'Connected';}return '';}
}
